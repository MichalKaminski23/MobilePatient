package pl.polsl.mobilepatient.data.repository

import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.storage.storage
import io.ktor.http.ContentType
import kotlin.time.Duration.Companion.hours
import pl.polsl.mobilepatient.data.dto.AppointmentDto
import pl.polsl.mobilepatient.data.dto.AppointmentInsertDto
import pl.polsl.mobilepatient.data.dto.AppointmentWithPatientDto
import pl.polsl.mobilepatient.data.dto.ClinicDto
import pl.polsl.mobilepatient.data.dto.DoctorPatientRelationDto
import pl.polsl.mobilepatient.data.dto.MedicalFileDto
import pl.polsl.mobilepatient.data.dto.MedicalFileInsertDto
import pl.polsl.mobilepatient.data.dto.MedicalRecordDto
import pl.polsl.mobilepatient.data.dto.MedicalRecordInsertDto
import pl.polsl.mobilepatient.data.dto.PrescriptionDto
import pl.polsl.mobilepatient.data.dto.PrescriptionInsertDto
import pl.polsl.mobilepatient.data.dto.ProfileDto
import pl.polsl.mobilepatient.data.network.SupabaseProvider
import pl.polsl.mobilepatient.data.security.InputValidator

class DoctorRepository {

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
    private val auditLogRepository = AuditLogRepository()

    fun getCurrentUserId(): String? {
        return client.auth.currentUserOrNull()?.id
    }

    suspend fun getAssignedPatients(doctorId: String): Result<List<ProfileDto>> {
        return try {
            val relations = client.from("doctor_patients")
                .select {
                    filter {
                        eq("doctor_id", doctorId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<DoctorPatientRelationDto>()

            val patientIds = relations.map { it.patient_id }.distinct()
            if (patientIds.isEmpty()) {
                return Result.success(emptyList())
            }

            val patients = client.from("profiles")
                .select {
                    filter {
                        isIn("id", patientIds)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<ProfileDto>()

            Result.success(patients)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getAllPatients(): Result<List<ProfileDto>> {
        return try {
            val patients = client.postgrest
                .rpc("list_assignable_patients")
                .decodeList<ProfileDto>()
            Result.success(patients)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun assignPatient(doctorId: String, patientId: String): Result<Unit> {
        return try {
            client.from("doctor_patients")
                .insert(
                    mapOf(
                        "doctor_id" to doctorId,
                        "patient_id" to patientId
                    )
                )

            try {
                auditLogRepository.logEvent(
                    action = "ASSIGN_PATIENT",
                    entityType = "doctor_patients",
                    entityId = patientId,
                    actorId = doctorId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun removeAssignedPatient(doctorId: String, patientId: String): Result<Unit> {
        return try {
            client.from("doctor_patients")
                .delete {
                    filter {
                        eq("doctor_id", doctorId)
                        eq("patient_id", patientId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "REMOVE_PATIENT",
                    entityType = "doctor_patients",
                    entityId = patientId,
                    actorId = doctorId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getPatientDetails(patientId: String): Result<ProfileDto> {
        return try {
            val profile = client.from("profiles")
                .select {
                    filter {
                        eq("id", patientId)
                    }
                }
                .decodeSingleOrNull<ProfileDto>()
                ?: return Result.failure(IllegalStateException("Nie znaleziono profilu pacjenta."))

            Result.success(profile)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getMedicalRecords(patientId: String): Result<List<MedicalRecordDto>> {
        return try {
            val records = client.from("medical_records")
                .select {
                    filter {
                        eq("patient_id", patientId)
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

    suspend fun updateMedicalRecord(recordId: String, description: String): Result<Unit> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))

            client.from("medical_records")
                .update(
                    mapOf("description" to description)
                ) {
                    filter {
                        eq("id", recordId)
                        eq("doctor_id", currentDoctorId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "UPDATE_RECORD",
                    entityType = "medical_records",
                    entityId = recordId,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun deleteMedicalRecord(recordId: String): Result<Unit> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))

            client.from("medical_records")
                .delete {
                    filter {
                        eq("id", recordId)
                        eq("doctor_id", currentDoctorId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "DELETE_RECORD",
                    entityType = "medical_records",
                    entityId = recordId,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getPrescriptionsForPatient(patientId: String): Result<List<PrescriptionDto>> {
        return try {
            val prescriptions = client.from("prescriptions")
                .select {
                    filter {
                        eq("patient_id", patientId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<PrescriptionDto>()

            val sorted = prescriptions.sortedByDescending { it.issued_at ?: "" }
            Result.success(sorted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getClinics(): Result<List<ClinicDto>> {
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

    suspend fun getMedicalFilesForPatient(patientId: String): Result<List<MedicalFileDto>> {
        return try {
            val files = client.from("medical_files")
                .select {
                    filter {
                        eq("patient_id", patientId)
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

            Result.success(filesWithUrls.sortedByDescending { it.created_at ?: "" })
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun uploadMedicalFileForPatient(
        patientId: String,
        doctorId: String,
        fileName: String,
        mimeType: String,
        bytes: ByteArray
    ): Result<MedicalFileDto> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))
            if (doctorId.isNotBlank() && doctorId != currentDoctorId) {
                return Result.failure(IllegalStateException("Niezgodny identyfikator zalogowanego lekarza."))
            }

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
            val storagePath = "$patientId/${System.currentTimeMillis()}_$cleanName"

            val bucket = client.storage.from("medical-scans")
            bucket.upload(path = storagePath, data = bytes) {
                upsert = true
                contentType = ContentType.parse(normalizedMime)
            }

            val insertDto = MedicalFileInsertDto(
                patient_id = patientId,
                uploaded_by = currentDoctorId,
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
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(inserted)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun deleteMedicalFileForPatient(fileId: String, storagePath: String): Result<Unit> {
        return try {
            try {
                client.storage.from("medical-scans").delete(listOf(storagePath))
            } catch (_: Exception) {}

            client.from("medical_files")
                .delete {
                    filter {
                        eq("id", fileId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "DELETE_FILE",
                    entityType = "medical_files",
                    entityId = fileId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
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

    suspend fun addMedicalRecord(record: MedicalRecordInsertDto): Result<MedicalRecordDto> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))
            val sanitizedRecord = record.copy(doctor_id = currentDoctorId)

            val newRecord = client.from("medical_records")
                .insert(sanitizedRecord) {
                    select()
                }
                .decodeSingle<MedicalRecordDto>()

            try {
                auditLogRepository.logEvent(
                    action = "CREATE_RECORD",
                    entityType = "medical_records",
                    entityId = newRecord.id,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(newRecord)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun createPrescription(prescription: PrescriptionInsertDto): Result<PrescriptionDto> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))
            val sanitizedPrescription = prescription.copy(doctor_id = currentDoctorId)

            val created = client.from("prescriptions")
                .insert(sanitizedPrescription) {
                    select()
                }
                .decodeSingle<PrescriptionDto>()

            try {
                auditLogRepository.logEvent(
                    action = "CREATE_PRESCRIPTION",
                    entityType = "prescriptions",
                    entityId = created.id,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(created)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun createAppointment(appointment: AppointmentInsertDto): Result<AppointmentDto> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))
            val sanitizedAppointment = appointment.copy(doctor_id = currentDoctorId)

            val created = client.from("appointments")
                .insert(sanitizedAppointment) {
                    select()
                }
                .decodeSingle<AppointmentDto>()

            try {
                auditLogRepository.logEvent(
                    action = "CREATE_APPOINTMENT",
                    entityType = "appointments",
                    entityId = created.id,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(created)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getAppointmentsForDoctor(doctorId: String): Result<List<AppointmentWithPatientDto>> {
        return try {
            val appointments = client.from("appointments")
                .select {
                    filter {
                        eq("doctor_id", doctorId)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<AppointmentDto>()

            if (appointments.isEmpty()) {
                return Result.success(emptyList())
            }

            val patientIds = appointments.map { patient -> patient.patient_id }.distinct()
            val patientsMap = client.from("profiles")
                .select {
                    filter {
                        isIn("id", patientIds)
                    }
                    limit(count = DEFAULT_LIST_LIMIT)
                }
                .decodeList<ProfileDto>()
                .associateBy { it.id }

            val resultList = appointments.map { appt ->
                val patient = patientsMap[appt.patient_id]
                val name = if (patient != null) {
                    "${patient.first_name} ${patient.last_name}"
                } else {
                    "Pacjent ID: ${appt.patient_id.take(8)}"
                }
                AppointmentWithPatientDto(
                    id = appt.id,
                    patient_id = appt.patient_id,
                    doctor_id = appt.doctor_id,
                    clinic_id = appt.clinic_id,
                    scheduled_at = appt.scheduled_at,
                    status = appt.status,
                    notes = appt.notes,
                    created_at = appt.created_at,
                    patient_name = name
                )
            }.sortedBy { appt -> appt.scheduled_at }

            Result.success(resultList)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun updateAppointmentStatus(appointmentId: String, newStatus: String): Result<Unit> {
        return try {
            val currentDoctorId = getCurrentUserId()
                ?: return Result.failure(IllegalStateException("Brak aktywnej sesji lekarza."))

            client.from("appointments")
                .update(
                    mapOf("status" to newStatus)
                ) {
                    filter {
                        eq("id", appointmentId)
                        eq("doctor_id", currentDoctorId)
                    }
                }

            try {
                auditLogRepository.logEvent(
                    action = "UPDATE_APPOINTMENT_STATUS",
                    entityType = "appointments",
                    entityId = appointmentId,
                    actorId = currentDoctorId
                )
            } catch (_: Exception) {
            }

            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
