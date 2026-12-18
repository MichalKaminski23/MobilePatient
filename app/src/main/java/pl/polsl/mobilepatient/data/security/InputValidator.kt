package pl.polsl.mobilepatient.data.security

import android.net.Uri
import java.io.ByteArrayOutputStream
import java.io.InputStream

object InputValidator {

    const val MAX_FILE_SIZE_BYTES = 10 * 1024 * 1024
    const val MAX_FILE_NAME_LENGTH = 100

    private val UUID_REGEX =
        Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")

    private val NON_PHONE_CHARS_REGEX = Regex("[^0-9+#*()-]")
    private val NON_STORAGE_NAME_CHARS_REGEX = Regex("[^a-zA-Z0-9._-]")
    private val CONTROL_AND_PATH_CHARS_REGEX = Regex("[\\p{Cntrl}/\\\\]+")

    fun isValidUuid(value: String?): Boolean {
        if (value.isNullOrBlank()) return false
        return UUID_REGEX.matches(value.trim())
    }

    fun extractValidPatientId(uri: Uri?): String? {
        if (uri == null) return null
        if (!uri.scheme.equals("medapp", ignoreCase = true)) return null
        if (!uri.host.equals("patient", ignoreCase = true)) return null
        if (!uri.encodedQuery.isNullOrEmpty() || !uri.fragment.isNullOrEmpty()) return null

        val segments = uri.pathSegments ?: return null
        if (segments.size != 1) return null

        val candidate = segments.first().trim()
        return if (isValidUuid(candidate)) candidate else null
    }

    fun sanitizeCoordinates(
        latitude: Double?,
        longitude: Double?,
        defaultLat: Double = 50.2885,
        defaultLng: Double = 18.6775
    ): Pair<Double, Double> {
        val validLat = latitude != null && latitude.isFinite() && latitude in -90.0..90.0
        val validLng = longitude != null && longitude.isFinite() && longitude in -180.0..180.0
        return if (validLat && validLng) {
            latitude to longitude
        } else {
            defaultLat to defaultLng
        }
    }

    fun sanitizePhoneForDialer(phone: String?): String? {
        if (phone.isNullOrBlank()) return null
        val cleaned = phone.trim().replace(NON_PHONE_CHARS_REGEX, "")
        val digitCount = cleaned.count { it.isDigit() }
        if (digitCount < 3 || cleaned.length > 25) return null
        return cleaned
    }

    fun sanitizeDisplayFileName(
        fileName: String,
        maxLength: Int = MAX_FILE_NAME_LENGTH
    ): String {
        var sanitized = fileName
            .replace(CONTROL_AND_PATH_CHARS_REGEX, "_")
            .trim()
        while (sanitized.contains("..")) {
            sanitized = sanitized.replace("..", "_")
        }
        sanitized = sanitized.trim('.')
        if (sanitized.length > maxLength) {
            sanitized = sanitized.take(maxLength)
        }
        return sanitized.ifBlank { "dokument" }
    }

    fun sanitizeStorageFileName(
        fileName: String,
        maxLength: Int = MAX_FILE_NAME_LENGTH
    ): String {
        var sanitized = sanitizeDisplayFileName(fileName, maxLength)
            .replace(NON_STORAGE_NAME_CHARS_REGEX, "_")
        while (sanitized.contains("..")) {
            sanitized = sanitized.replace("..", "_")
        }
        sanitized = sanitized.trim('.')
        if (sanitized.length > maxLength) {
            sanitized = sanitized.take(maxLength)
        }
        return sanitized.ifBlank { "dokument" }
    }

    fun readStreamBounded(
        inputStream: InputStream,
        maxBytes: Int = MAX_FILE_SIZE_BYTES
    ): ByteArray? {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8 * 1024)
        var total = 0
        while (true) {
            val read = inputStream.read(buffer)
            if (read == -1) break
            total += read
            if (total > maxBytes) {
                return null
            }
            output.write(buffer, 0, read)
        }
        return output.toByteArray()
    }

    fun hasValidMagicBytes(bytes: ByteArray, normalizedMimeType: String): Boolean {
        if (bytes.size < 4) return false
        return when (normalizedMimeType.lowercase()) {
            "application/pdf" ->
                bytes.size >= 5 &&
                        bytes[0] == 0x25.toByte() && // %
                        bytes[1] == 0x50.toByte() && // P
                        bytes[2] == 0x44.toByte() && // D
                        bytes[3] == 0x46.toByte() && // F
                        bytes[4] == 0x2D.toByte()    // -

            "image/jpeg" ->
                bytes[0] == 0xFF.toByte() &&
                        bytes[1] == 0xD8.toByte() &&
                        bytes[2] == 0xFF.toByte()

            "image/png" ->
                bytes.size >= 8 &&
                        bytes[0] == 0x89.toByte() &&
                        bytes[1] == 0x50.toByte() &&
                        bytes[2] == 0x4E.toByte() &&
                        bytes[3] == 0x47.toByte() &&
                        bytes[4] == 0x0D.toByte() &&
                        bytes[5] == 0x0A.toByte() &&
                        bytes[6] == 0x1A.toByte() &&
                        bytes[7] == 0x0A.toByte()

            "image/webp" ->
                bytes.size >= 12 &&
                        bytes[0] == 0x52.toByte() && // R
                        bytes[1] == 0x49.toByte() && // I
                        bytes[2] == 0x46.toByte() && // F
                        bytes[3] == 0x46.toByte() && // F
                        bytes[8] == 0x57.toByte() && // W
                        bytes[9] == 0x45.toByte() && // E
                        bytes[10] == 0x42.toByte() && // B
                        bytes[11] == 0x50.toByte()    // P

            else -> false
        }
    }
}
