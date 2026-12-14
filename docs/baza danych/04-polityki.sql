-- ============================================================================
-- 04-polityki.sql — Polityki Row-Level Security (tabele public.* i Storage)
-- Wymaga wcześniejszego wykonania: 01-schemat.sql, 02-funkcje.sql, 03-storage.sql
-- ============================================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clinics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.doctor_patients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.appointments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medical_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.prescriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medical_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- 1. PLACÓWKI MEDYCZNE (public.clinics) — publiczny odczyt, zapis tylko Admin
-- ============================================================================

DROP POLICY IF EXISTS "Publiczny odczyt placówek" ON public.clinics;
CREATE POLICY "Publiczny odczyt placówek" ON public.clinics
FOR SELECT TO anon, authenticated
USING (true);

DROP POLICY IF EXISTS "Admin clinics insert" ON public.clinics;
CREATE POLICY "Admin clinics insert" ON public.clinics
FOR INSERT TO authenticated
WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "Admin clinics update" ON public.clinics;
CREATE POLICY "Admin clinics update" ON public.clinics
FOR UPDATE TO authenticated
USING (private.is_admin())
WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "Admin clinics delete" ON public.clinics;
CREATE POLICY "Admin clinics delete" ON public.clinics
FOR DELETE TO authenticated
USING (private.is_admin());

-- ============================================================================
-- 2. PROFILE UŻYTKOWNIKÓW (public.profiles) — ścisła izolacja (API1, API3, T03, T04)
-- ============================================================================

DROP POLICY IF EXISTS "Odczyt własnego profilu" ON public.profiles;
CREATE POLICY "Odczyt własnego profilu" ON public.profiles
FOR SELECT TO authenticated
USING (auth.uid() = id);

DROP POLICY IF EXISTS "Lekarz widzi przypisanych pacjentów" ON public.profiles;
CREATE POLICY "Lekarz widzi przypisanych pacjentów" ON public.profiles
FOR SELECT TO authenticated
USING (
    private.is_assigned_doctor(id)
    OR (
        private.is_doctor()
        AND EXISTS (
            SELECT 1 FROM public.appointments a
            WHERE a.doctor_id = auth.uid() AND a.patient_id = profiles.id
        )
    )
);

DROP POLICY IF EXISTS "Admin profiles select" ON public.profiles;
CREATE POLICY "Admin profiles select" ON public.profiles
FOR SELECT TO authenticated
USING (private.is_admin());

-- Kolumny chronione (role, pesel, must_change_password) blokuje trigger private.guard_profile_update.
DROP POLICY IF EXISTS "Aktualizacja własnego profilu" ON public.profiles;
CREATE POLICY "Aktualizacja własnego profilu" ON public.profiles
FOR UPDATE TO authenticated
USING (auth.uid() = id)
WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "Admin profiles insert" ON public.profiles;
CREATE POLICY "Admin profiles insert" ON public.profiles
FOR INSERT TO authenticated
WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "Admin profiles update role" ON public.profiles;
CREATE POLICY "Admin profiles update role" ON public.profiles
FOR UPDATE TO authenticated
USING (private.is_admin())
WITH CHECK (private.is_admin());

-- ============================================================================
-- 3. RELACJA LEKARZ–PACJENT (public.doctor_patients) — weryfikacja roli lekarza (API5, T05)
-- ============================================================================

DROP POLICY IF EXISTS "Lekarz widzi doctor_patients" ON public.doctor_patients;
CREATE POLICY "Lekarz widzi doctor_patients" ON public.doctor_patients
FOR SELECT TO authenticated
USING (
    (private.is_doctor() AND doctor_id = auth.uid())
    OR patient_id = auth.uid()
    OR private.is_admin()
);

DROP POLICY IF EXISTS "Lekarz insert doctor_patients" ON public.doctor_patients;
CREATE POLICY "Lekarz insert doctor_patients" ON public.doctor_patients
FOR INSERT TO authenticated
WITH CHECK (
    private.is_doctor()
    AND doctor_id = auth.uid()
    AND private.has_role(patient_id, 'patient')
);

DROP POLICY IF EXISTS "Lekarz delete doctor_patients" ON public.doctor_patients;
CREATE POLICY "Lekarz delete doctor_patients" ON public.doctor_patients
FOR DELETE TO authenticated
USING (
    private.is_doctor()
    AND doctor_id = auth.uid()
);

-- ============================================================================
-- 4. DOKUMENTACJA MEDYCZNA (public.medical_records) — pacjent lub przypisany lekarz (T03, T05)
-- ============================================================================

DROP POLICY IF EXISTS "Lekarz medical_records select" ON public.medical_records;
CREATE POLICY "Lekarz medical_records select" ON public.medical_records
FOR SELECT TO authenticated
USING (
    patient_id = auth.uid()
    OR (private.is_doctor() AND doctor_id = auth.uid())
    OR private.is_assigned_doctor(patient_id)
);

DROP POLICY IF EXISTS "Lekarz medical_records insert" ON public.medical_records;
CREATE POLICY "Lekarz medical_records insert" ON public.medical_records
FOR INSERT TO authenticated
WITH CHECK (
    private.is_assigned_doctor(patient_id)
    AND doctor_id = auth.uid()
);

DROP POLICY IF EXISTS "Lekarz medical_records update" ON public.medical_records;
CREATE POLICY "Lekarz medical_records update" ON public.medical_records
FOR UPDATE TO authenticated
USING (
    private.is_assigned_doctor(patient_id)
    AND doctor_id = auth.uid()
)
WITH CHECK (
    private.is_assigned_doctor(patient_id)
    AND doctor_id = auth.uid()
);

DROP POLICY IF EXISTS "Lekarz medical_records delete" ON public.medical_records;
CREATE POLICY "Lekarz medical_records delete" ON public.medical_records
FOR DELETE TO authenticated
USING (
    private.is_assigned_doctor(patient_id)
    AND doctor_id = auth.uid()
);

-- ============================================================================
-- 5. E-RECEPTY (public.prescriptions) — pacjent (odczyt/realizacja) lub przypisany lekarz
-- ============================================================================

DROP POLICY IF EXISTS "Lekarz prescriptions select" ON public.prescriptions;
CREATE POLICY "Lekarz prescriptions select" ON public.prescriptions
FOR SELECT TO authenticated
USING (
    patient_id = auth.uid()
    OR (private.is_doctor() AND doctor_id = auth.uid())
    OR private.is_assigned_doctor(patient_id)
);

DROP POLICY IF EXISTS "Lekarz prescriptions insert" ON public.prescriptions;
CREATE POLICY "Lekarz prescriptions insert" ON public.prescriptions
FOR INSERT TO authenticated
WITH CHECK (
    private.is_assigned_doctor(patient_id)
    AND doctor_id = auth.uid()
);

-- Modyfikację kolumn przez pacjenta ogranicza dodatkowo trigger private.guard_prescription_update.
DROP POLICY IF EXISTS "Prescriptions update (lekarz lub pacjent)" ON public.prescriptions;
CREATE POLICY "Prescriptions update (lekarz lub pacjent)" ON public.prescriptions
FOR UPDATE TO authenticated
USING (
    patient_id = auth.uid()
    OR (private.is_assigned_doctor(patient_id) AND doctor_id = auth.uid())
)
WITH CHECK (
    patient_id = auth.uid()
    OR (private.is_assigned_doctor(patient_id) AND doctor_id = auth.uid())
);

-- ============================================================================
-- 6. WIZYTY (public.appointments) — pacjent lub przypisany/wybrany lekarz
-- ============================================================================

DROP POLICY IF EXISTS "Lekarz appointments select" ON public.appointments;
CREATE POLICY "Lekarz appointments select" ON public.appointments
FOR SELECT TO authenticated
USING (
    patient_id = auth.uid()
    OR (private.is_doctor() AND doctor_id = auth.uid())
);

DROP POLICY IF EXISTS "Appointments insert (lekarz lub pacjent)" ON public.appointments;
CREATE POLICY "Appointments insert (lekarz lub pacjent)" ON public.appointments
FOR INSERT TO authenticated
WITH CHECK (
    (
        patient_id = auth.uid()
        AND status = 'scheduled'
        AND private.has_role(doctor_id, 'doctor')
    )
    OR (
        private.is_assigned_doctor(patient_id)
        AND doctor_id = auth.uid()
    )
);

-- Modyfikację kolumn przez pacjenta ogranicza dodatkowo trigger private.guard_appointment_update.
DROP POLICY IF EXISTS "Appointments update (lekarz lub pacjent)" ON public.appointments;
CREATE POLICY "Appointments update (lekarz lub pacjent)" ON public.appointments
FOR UPDATE TO authenticated
USING (
    patient_id = auth.uid()
    OR (private.is_doctor() AND doctor_id = auth.uid())
)
WITH CHECK (
    patient_id = auth.uid()
    OR (private.is_doctor() AND doctor_id = auth.uid())
);

-- ============================================================================
-- 7. METADANE SKANÓW (public.medical_files) — właściciel lub przypisany lekarz (T06)
-- ============================================================================

DROP POLICY IF EXISTS "Medical files select" ON public.medical_files;
CREATE POLICY "Medical files select" ON public.medical_files
FOR SELECT TO authenticated
USING (
    patient_id = auth.uid()
    OR private.is_assigned_doctor(patient_id)
);

DROP POLICY IF EXISTS "Medical files insert" ON public.medical_files;
CREATE POLICY "Medical files insert" ON public.medical_files
FOR INSERT TO authenticated
WITH CHECK (
    uploaded_by = auth.uid()
    AND split_part(storage_path, '/', 1) = patient_id::text
    AND (
        patient_id = auth.uid()
        OR private.is_assigned_doctor(patient_id)
    )
);

DROP POLICY IF EXISTS "Medical files delete" ON public.medical_files;
CREATE POLICY "Medical files delete" ON public.medical_files
FOR DELETE TO authenticated
USING (
    patient_id = auth.uid()
    OR private.is_assigned_doctor(patient_id)
);

-- ============================================================================
-- 8. SUPABASE STORAGE (storage.objects, bucket 'medical-scans') — izolacja katalogu (API1, T06)
-- ============================================================================

DROP POLICY IF EXISTS "Medical scans select" ON storage.objects;
CREATE POLICY "Medical scans select" ON storage.objects
FOR SELECT TO authenticated
USING (
    bucket_id = 'medical-scans'
    AND private.can_access_patient_folder((storage.foldername(name))[1])
);

DROP POLICY IF EXISTS "Medical scans insert" ON storage.objects;
CREATE POLICY "Medical scans insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
    bucket_id = 'medical-scans'
    AND private.can_access_patient_folder((storage.foldername(name))[1])
);

DROP POLICY IF EXISTS "Medical scans update" ON storage.objects;
CREATE POLICY "Medical scans update" ON storage.objects
FOR UPDATE TO authenticated
USING (
    bucket_id = 'medical-scans'
    AND private.can_access_patient_folder((storage.foldername(name))[1])
)
WITH CHECK (
    bucket_id = 'medical-scans'
    AND private.can_access_patient_folder((storage.foldername(name))[1])
);

DROP POLICY IF EXISTS "Medical scans delete" ON storage.objects;
CREATE POLICY "Medical scans delete" ON storage.objects
FOR DELETE TO authenticated
USING (
    bucket_id = 'medical-scans'
    AND private.can_access_patient_folder((storage.foldername(name))[1])
);

-- ============================================================================
-- 9. DZIENNIK AUDYTOWY (public.audit_logs) — niemodyfikowalny, bez spoofingu actor_id (T11)
-- ============================================================================

DROP POLICY IF EXISTS "Admin audit_logs select" ON public.audit_logs;
CREATE POLICY "Admin audit_logs select" ON public.audit_logs
FOR SELECT TO authenticated
USING (private.is_admin());

DROP POLICY IF EXISTS "Zalogowani moga tworzyc audit_logs" ON public.audit_logs;
CREATE POLICY "Zalogowani moga tworzyc audit_logs" ON public.audit_logs
FOR INSERT TO authenticated
WITH CHECK (actor_id = auth.uid());