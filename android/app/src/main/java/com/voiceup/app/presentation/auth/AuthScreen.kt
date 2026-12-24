package com.voiceup.app.presentation.auth

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import com.voiceup.app.BuildConfig
import kotlinx.coroutines.launch
import com.voiceup.app.R
import com.voiceup.app.domain.model.AuthError
import com.voiceup.app.presentation.theme.appBackground

@Composable
fun AuthScreen(
    state: AuthUiState,
    onSubmit: (String) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var choosing by remember { mutableStateOf(false) }
    var selectionFailed by remember { mutableStateOf(false) }
    fun chooseAccount() {
        if (choosing || state.loading) return
        choosing = true
        selectionFailed = false
        scope.launch {
            try {
                val option = GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_CLIENT_ID).build()
                val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
                val result = CredentialManager.create(context).getCredential(context, request)
                if (result.credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                    onSubmit(GoogleIdTokenCredential.createFrom(result.credential.data).idToken)
                } else {
                    selectionFailed = true
                }
            } catch (_: GetCredentialCancellationException) {
                // The user dismissed Google's account chooser.
            } catch (_: GetCredentialException) {
                selectionFailed = true
            } catch (_: GoogleIdTokenParsingException) {
                selectionFailed = true
            } finally {
                choosing = false
            }
        }
    }
    Column(
        Modifier
            .fillMaxSize()
            .background(appBackground())
            .safeDrawingPadding()
            .verticalScroll(rememberScrollState())
            .padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp, androidx.compose.ui.Alignment.CenterVertically),
    ) {
        Text(
            stringResource(R.string.app_name),
            style = MaterialTheme.typography.displaySmall,
            color = MaterialTheme.colorScheme.primary,
        )
        if (selectionFailed) {
            Text(stringResource(R.string.auth_error_invalid_credentials), color = MaterialTheme.colorScheme.error)
        } else state.error?.let {
            Text(stringResource(errorRes(it)), color = MaterialTheme.colorScheme.error)
            state.errorDetail?.let { d ->
                Text(
                    stringResource(R.string.auth_error_detail, d),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        Button(onClick = ::chooseAccount, enabled = !state.loading && !choosing, modifier = Modifier.fillMaxWidth()) {
            if (state.loading || choosing) {
                CircularProgressIndicator(Modifier.padding(2.dp), strokeWidth = 2.dp)
            } else {
                Text(stringResource(R.string.auth_google))
            }
        }
    }
}

private fun errorRes(e: AuthError): Int = when (e) {
    AuthError.InvalidCredentials -> R.string.auth_error_invalid_credentials
    AuthError.EmailInUse -> R.string.auth_error_email_in_use
    AuthError.Network -> R.string.auth_error_network
    AuthError.NotEnabled -> R.string.auth_error_not_enabled
    AuthError.Unknown -> R.string.auth_error_unknown
}
