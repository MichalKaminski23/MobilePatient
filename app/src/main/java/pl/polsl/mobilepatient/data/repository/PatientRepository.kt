package pl.polsl.mobilepatient.data.repository

import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.storage.storage
import io.ktor.http.ContentType
import pl.polsl.mobilepatient.data.dto.AppointmentDto
import pl.polsl.mobilepatient.data.dto.AppointmentInsertDto
import pl.polsl.mobilepatient.data.dto.ClinicDto
import pl.polsl.mobilepatient.data.dto.MedicalFileDto
import pl.polsl.mobilepatient.data.dto.MedicalFileInsertDto
import pl.polsl.mobilepatient.data.dto.MedicalRecordDto
import pl.polsl.mobilepatient.data.dto.PatientAppointmentDetailsDto
import pl.polsl.mobilepatient.data.dto.PrescriptionDto
import pl.polsl.mobilepatient.data.dto.ProfileDto
import pl.polsl.mobilepatient.data.network.SupabaseProvider
import pl.polsl.mobilepatient.data.security.InputValidator
import kotlin.time.Duration.Companion.hours

class PatientRepository {

    companion object {
        private const val DEFAULT_LIST_LIMIT = 200L
        private const val MAX_FILE_SIZE_BYTES = InputValidator.MAX_FILE_SIZE_BYTES
        private val ALLOWED_MIME_TYPES = setOf(
            "image/jpeg",
            "image/png",
            "image/webp",
            "application/pdf"
        )
    }

    private val client = SupabaseProvider.client
    private val userRepository = UserRepository()
    private val auditLogRepository = AuditLogRepository()

    suspend fun getCurrentUserId(): String? {
        return userRepository.getCurrentUserId()
    }

    suspend fun getMyMedicalRecords(): Result<List<MedicalRecordDto>> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            val records = client.from("medical_records")
                .select {
                    filter {
                        eq("patient_id", userId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<MedicalRecordDto>()

            val sorted = records.sortedByDescending { it.created_at ?: "" }
            Result.success(sorted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getMyPrescriptions(): Result<List<PrescriptionDto>> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            val prescriptions = client.from("prescriptions")
                .select {
                    filter {
                        eq("patient_id", userId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<PrescriptionDto>()

            val sorted = prescriptions.sortedByDescending { it.issued_at ?: it.valid_until }
            Result.success(sorted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun fulfillPrescription(prescriptionId: String): Result<Unit> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            client.from("prescriptions")
                .update({
                    set("status", "fulfilled")
                }) {
                    filter {
                        eq("id", prescriptionId)
                        eq("patient_id", userId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "FULFILL_PRESCRIPTION",
                    entityType = "prescriptions",
                    entityId = prescriptionId,
                    actorId = userId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getMyMedicalFiles(): Result<List<MedicalFileDto>> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            val files = client.from("medical_files")
                .select {
                    filter {
                        eq("patient_id", userId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<MedicalFileDto>()

            val bucket = client.storage.from("medical-scans")
            val filesWithUrls = files.map { file ->
                val signedUrl = try {
                    bucket.createSignedUrl(path = file.storage_path, expiresIn = 1.hours)
                } catch (_: Exception) {
                    null
                }
                file.copy(signed_url = signedUrl)
            }

            val sorted = filesWithUrls.sortedByDescending { it.created_at ?: "" }
            Result.success(sorted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun downloadFileBytes(storagePath: String): Result<ByteArray> {
        return try {
            val bucket = client.storage.from("medical-scans")
            val bytes = bucket.downloadAuthenticated(storagePath)
            Result.success(bytes)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun deleteMedicalFile(fileId: String, storagePath: String): Result<Unit> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            try {
                client.storage.from("medical-scans").delete(listOf(storagePath))
            } catch (_: Exception) {
            }

            client.from("medical_files")
                .delete {
                    filter {
                        eq("id", fileId)
                        eq("patient_id", userId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "DELETE_FILE",
                    entityType = "medical_files",
                    entityId = fileId,
                    actorId = userId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun uploadMedicalScan(
        fileName: String,
        mimeType: String,
        bytes: ByteArray
    ): Result<MedicalFileDto> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            if (bytes.size > MAX_FILE_SIZE_BYTES) {
                return Result.failure(IllegalArgumentException("Maksymalny rozmiar pliku to 10 MB."))
            }
            val normalizedMime = if (mimeType.equals("image/jpg", ignoreCase = true)) {
                "image/jpeg"
            } else {
                mimeType.lowercase()
            }
            if (normalizedMime !in ALLOWED_MIME_TYPES) {
                return Result.failure(
                    IllegalArgumentException("Obsługiwane są wyłącznie pliki JPG, PNG, WEBP oraz PDF.")
                )
            }

            if (!InputValidator.hasValidMagicBytes(bytes, normalizedMime)) {
                return Result.failure(
                    IllegalArgumentException("Zawartość pliku nie odpowiada deklarowanemu formatowi.")
                )
            }

            val safeDisplayName = InputValidator.sanitizeDisplayFileName(fileName)
            val cleanName = InputValidator.sanitizeStorageFileName(safeDisplayName)
            val storagePath = "$userId/${System.currentTimeMillis()}_$cleanName"

            val bucket = client.storage.from("medical-scans")
            bucket.upload(path = storagePath, data = bytes) {
                upsert = true
                contentType = ContentType.parse(normalizedMime)
            }

            val insertDto = MedicalFileInsertDto(
                patient_id = userId,
                uploaded_by = userId,
                medical_record_id = null,
                storage_path = storagePath,
                file_name = safeDisplayName,
                mime_type = normalizedMime
            )

            val inserted = client.from("medical_files")
                .insert(insertDto) {
                    select()
                }
                .decodeSingle<MedicalFileDto>()

            try {
                auditLogRepository.logEvent(
                    action = "UPLOAD_FILE",
                    entityType = "medical_files",
                    entityId = inserted.id,
                    actorId = userId
                )
            } catch (_: Exception) {
            }

            val signedUrl = try {
                bucket.createSignedUrl(path = storagePath, expiresIn = 1.hours)
            } catch (_: Exception) {
                null
            }

            Result.success(inserted.copy(signed_url = signedUrl))
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getAvailableClinics(): Result<List<ClinicDto>> {
        return try {
            val clinics = client.from("clinics")
                .select {
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<ClinicDto>()
            Result.success(clinics)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getAvailableDoctors(): Result<List<ProfileDto>> {
        return try {
            val doctors = client.postgrest
                .rpc("get_public_doctors")
                .decodeList<ProfileDto>()
            Result.success(doctors)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getMyPatientAppointments(): Result<List<PatientAppointmentDetailsDto>> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            val appointments = client.from("appointments")
                .select {
                    filter {
                        eq("patient_id", userId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<AppointmentDto>()

            val clinics = getAvailableClinics().getOrDefault(emptyList()).associateBy { it.id }
            val doctors = getAvailableDoctors().getOrDefault(emptyList()).associateBy { it.id }

            val detailed = appointments.map { app ->
                val clinic = clinics[app.clinic_id]
                val doctor = doctors[app.doctor_id]
                val docName =
                    if (doctor != null) "dr ${doctor.first_name} ${doctor.last_name}" else "Lekarz prowadzący"

                PatientAppointmentDetailsDto(
                    id = app.id,
                    patient_id = app.patient_id,
                    doctor_id = app.doctor_id,
                    clinic_id = app.clinic_id,
                    scheduled_at = app.scheduled_at,
                    status = app.status,
                    notes = app.notes,
                    created_at = app.created_at,
                    doctor_name = docName,
                    clinic_name = clinic?.name ?: "Placówka medyczna",
                    clinic_address = clinic?.address
                )
            }

            val sorted = detailed.sortedByDescending { it.scheduled_at }
            Result.success(sorted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun bookAppointment(appointment: AppointmentInsertDto): Result<AppointmentDto> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            val sanitizedAppointment = appointment.copy(
                patient_id = userId,
                status = "scheduled"
            )

            val inserted = client.from("appointments")
                .insert(sanitizedAppointment) {
                    select()
                }
                .decodeSingle<AppointmentDto>()

            try {
                auditLogRepository.logEvent(
                    action = "BOOK_APPOINTMENT",
                    entityType = "appointments",
                    entityId = inserted.id,
                    actorId = userId
                )
            } catch (_: Exception) {
            }

            Result.success(inserted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun cancelAppointment(appointmentId: String): Result<Unit> {
        return try {
            val userId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji użytkownika."))

            client.from("appointments")
                .update({
                    set("status", "cancelled")
                }) {
                    filter {
                        eq("id", appointmentId)
                        eq("patient_id", userId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "CANCEL_APPOINTMENT",
                    entityType = "appointments",
                    entityId = appointmentId,
                    actorId = userId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
