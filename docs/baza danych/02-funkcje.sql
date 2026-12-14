-- ============================================================================
-- 02-funkcje.sql — Funkcje pomocnicze RLS, triggery integralności i RPC
-- Wymaga wcześniejszego wykonania: 01-schemat.sql
--
-- Funkcje wewnętrzne (triggery i helpery RLS) znajdują się w nieeksponowanym
-- schemacie `private` (brak ekspozycji w PostgREST /rest/v1/rpc/*).
-- Wszystkie funkcje SECURITY DEFINER jawnie ustawiają search_path = public, private.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated, service_role, supabase_auth_admin;

-- ============================================================================
-- 1. REJESTRACJA UŻYTKOWNIKA (auth.users -> public.profiles)
-- ============================================================================

-- Zawsze ustawia role = 'patient' i must_change_password = false (ochrona przed API3/API5).
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger AS $$
BEGIN
    INSERT INTO public.profiles (id, first_name, last_name, role, must_change_password)
    VALUES (
        new.id,
        COALESCE(NULLIF(trim(new.raw_user_meta_data->>'first_name'), ''), 'Imię'),
        COALESCE(NULLIF(trim(new.raw_user_meta_data->>'last_name'), ''), 'Nazwisko'),
        'patient',
        false
    );
    RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, private;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION private.handle_new_user();

REVOKE ALL ON FUNCTION private.handle_new_user() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.handle_new_user() TO supabase_auth_admin, service_role;

-- ============================================================================
-- 2. FUNKCJE POMOCNICZE RLS (schemat private — niedostępne przez RPC)
-- ============================================================================

CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'admin'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

CREATE OR REPLACE FUNCTION private.is_doctor()
RETURNS boolean AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'doctor'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

CREATE OR REPLACE FUNCTION private.has_role(p_user_id UUID, p_role TEXT)
RETURNS boolean AS $$
BEGIN
    IF p_user_id IS NULL OR p_role IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = p_user_id AND role = p_role
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

CREATE OR REPLACE FUNCTION private.is_assigned_doctor(p_patient_id UUID)
RETURNS boolean AS $$
BEGIN
    IF auth.uid() IS NULL OR p_patient_id IS NULL THEN
        RETURN false;
    END IF;
    RETURN private.is_doctor() AND EXISTS (
        SELECT 1 FROM public.doctor_patients
        WHERE doctor_id = auth.uid() AND patient_id = p_patient_id
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

-- Weryfikacja dostępu do folderu pacjenta w Supabase Storage (ścieżka: <patient_id>/<plik>).
CREATE OR REPLACE FUNCTION private.can_access_patient_folder(p_folder TEXT)
RETURNS boolean AS $$
BEGIN
    IF auth.uid() IS NULL OR p_folder IS NULL OR p_folder = '' THEN
        RETURN false;
    END IF;
    IF p_folder = auth.uid()::text THEN
        RETURN true;
    END IF;
    RETURN EXISTS (
        SELECT 1
        FROM public.doctor_patients dp
        JOIN public.profiles p ON p.id = dp.doctor_id
        WHERE dp.doctor_id = auth.uid()
          AND p.role = 'doctor'
          AND dp.patient_id::text = p_folder
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

REVOKE ALL ON FUNCTION private.is_admin() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.is_doctor() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.has_role(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.is_assigned_doctor(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.can_access_patient_folder(TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION private.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_doctor() TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_role(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_assigned_doctor(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION private.can_access_patient_folder(TEXT) TO authenticated;

-- ============================================================================
-- 3. TRIGGERY OCHRONY PRZED MASS ASSIGNMENT (API3 / T04)
-- ============================================================================

CREATE OR REPLACE FUNCTION private.guard_profile_update()
RETURNS trigger AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND NOT private.is_admin() THEN
        IF NEW.role IS DISTINCT FROM OLD.role THEN
            RAISE EXCEPTION 'Zmiana roli wymaga uprawnień administratora.'
                USING ERRCODE = '42501';
        END IF;
        IF NEW.pesel IS DISTINCT FROM OLD.pesel THEN
            RAISE EXCEPTION 'Modyfikacja numeru PESEL wymaga uprawnień administratora.'
                USING ERRCODE = '42501';
        END IF;
        IF NEW.created_at IS DISTINCT FROM OLD.created_at THEN
            RAISE EXCEPTION 'Nie można modyfikować daty utworzenia profilu.'
                USING ERRCODE = '42501';
        END IF;
        IF NEW.must_change_password IS DISTINCT FROM OLD.must_change_password
           AND NOT (OLD.must_change_password = true AND NEW.must_change_password = false) THEN
            RAISE EXCEPTION 'Niedozwolona zmiana flagi must_change_password.'
                USING ERRCODE = '42501';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, private;

DROP TRIGGER IF EXISTS trg_guard_profile_update ON public.profiles;
CREATE TRIGGER trg_guard_profile_update
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION private.guard_profile_update();

CREATE OR REPLACE FUNCTION private.guard_prescription_update()
RETURNS trigger AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND NOT private.is_admin() AND NOT private.is_doctor() THEN
        IF NEW.patient_id IS DISTINCT FROM OLD.patient_id
           OR NEW.doctor_id IS DISTINCT FROM OLD.doctor_id
           OR NEW.medical_record_id IS DISTINCT FROM OLD.medical_record_id
           OR NEW.code IS DISTINCT FROM OLD.code
           OR NEW.medications IS DISTINCT FROM OLD.medications
           OR NEW.issued_at IS DISTINCT FROM OLD.issued_at
           OR NEW.valid_until IS DISTINCT FROM OLD.valid_until THEN
            RAISE EXCEPTION 'Pacjent nie może modyfikować treści e-recepty.'
                USING ERRCODE = '42501';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status
           AND NOT (OLD.status = 'active' AND NEW.status = 'fulfilled') THEN
            RAISE EXCEPTION 'Pacjent może jedynie oznaczyć aktywną e-receptę jako zrealizowaną.'
                USING ERRCODE = '42501';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, private;

DROP TRIGGER IF EXISTS trg_guard_prescription_update ON public.prescriptions;
CREATE TRIGGER trg_guard_prescription_update
    BEFORE UPDATE ON public.prescriptions
    FOR EACH ROW EXECUTE FUNCTION private.guard_prescription_update();

CREATE OR REPLACE FUNCTION private.guard_appointment_update()
RETURNS trigger AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND NOT private.is_admin() AND NOT private.is_doctor() THEN
        IF NEW.patient_id IS DISTINCT FROM OLD.patient_id
           OR NEW.doctor_id IS DISTINCT FROM OLD.doctor_id
           OR NEW.clinic_id IS DISTINCT FROM OLD.clinic_id
           OR NEW.scheduled_at IS DISTINCT FROM OLD.scheduled_at
           OR NEW.notes IS DISTINCT FROM OLD.notes
           OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
            RAISE EXCEPTION 'Pacjent nie może modyfikować szczegółów wizyty.'
                USING ERRCODE = '42501';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status
           AND NOT (OLD.status = 'scheduled' AND NEW.status = 'cancelled') THEN
            RAISE EXCEPTION 'Pacjent może jedynie odwołać zaplanowaną wizytę.'
                USING ERRCODE = '42501';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, private;

DROP TRIGGER IF EXISTS trg_guard_appointment_update ON public.appointments;
CREATE TRIGGER trg_guard_appointment_update
    BEFORE UPDATE ON public.appointments
    FOR EACH ROW EXECUTE FUNCTION private.guard_appointment_update();

REVOKE ALL ON FUNCTION private.guard_profile_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_prescription_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_appointment_update() FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 4. FUNKCJE RPC O MINIMALNYM ZAKRESIE DANYCH (API3 — tylko dla authenticated)
-- ============================================================================

-- Lista lekarzy dla zalogowanego użytkownika (bez PESEL, telefonu i adresu).
CREATE OR REPLACE FUNCTION public.get_public_doctors()
RETURNS TABLE (
    id UUID,
    first_name TEXT,
    last_name TEXT,
    role TEXT
) AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Wymagane uwierzytelnienie.' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    SELECT p.id, p.first_name, p.last_name, p.role
    FROM public.profiles p
    WHERE p.role = 'doctor'
    ORDER BY p.last_name, p.first_name
    LIMIT 100;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

-- Lista pacjentów do przypisania przez lekarza/admina (zamaskowany PESEL, bez telefonu i adresu).
CREATE OR REPLACE FUNCTION public.list_assignable_patients()
RETURNS TABLE (
    id UUID,
    first_name TEXT,
    last_name TEXT,
    pesel TEXT,
    role TEXT
) AS $$
BEGIN
    IF NOT (private.is_doctor() OR private.is_admin()) THEN
        RAISE EXCEPTION 'Brak uprawnień do listy pacjentów.' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    SELECT
        p.id,
        p.first_name,
        p.last_name,
        CASE
            WHEN p.pesel IS NOT NULL AND length(p.pesel) >= 4
                THEN repeat('*', length(p.pesel) - 4) || right(p.pesel, 4)
            ELSE NULL
        END AS pesel,
        p.role
    FROM public.profiles p
    WHERE p.role = 'patient'
    ORDER BY p.last_name, p.first_name
    LIMIT 100;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public, private;

REVOKE ALL ON FUNCTION public.get_public_doctors() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_assignable_patients() FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_public_doctors() TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_assignable_patients() TO authenticated;