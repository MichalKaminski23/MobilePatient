-- ============================================================================
-- 03-storage.sql — Prywatny bucket Supabase Storage na skany medyczne
-- Wymaga wcześniejszego wykonania: 01-schemat.sql
-- Limity serwerowe (API4 / T06): max 10 MB, dozwolone typy JPG/PNG/WEBP/PDF.
-- ============================================================================

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'medical-scans',
    'medical-scans',
    false,
    10485760,
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;