package pl.polsl.mobilepatient

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.compose.runtime.mutableStateOf
import androidx.fragment.app.FragmentActivity
import pl.polsl.mobilepatient.data.network.SupabaseProvider
import pl.polsl.mobilepatient.data.security.InputValidator
import pl.polsl.mobilepatient.notifications.NotificationHelper
import pl.polsl.mobilepatient.ui.theme.ThemeManager

class MainActivity : FragmentActivity() {

    private val deepLinkPatientIdState = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        SupabaseProvider.init(applicationContext)
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
        ThemeManager.init(applicationContext)
        NotificationHelper.createNotificationChannels(applicationContext)
        deepLinkPatientIdState.value = extractPatientIdFromIntent(intent)
        setContent {
            MobilePatientApp(deepLinkPatientId = deepLinkPatientIdState.value)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val parsedPatientId = extractPatientIdFromIntent(intent)
        if (parsedPatientId != null) {
            deepLinkPatientIdState.value = parsedPatientId
        }
    }

    private fun extractPatientIdFromIntent(intent: Intent?): String? {
        return InputValidator.extractValidPatientId(intent?.data)
    }
}
