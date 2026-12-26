package com.voiceup.app.presentation.auth

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.voiceup.app.domain.model.AuthError
import com.voiceup.app.domain.model.AuthException
import com.voiceup.app.domain.repository.AuthRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class AuthUiState(
    val loading: Boolean = false,
    val error: AuthError? = null,
    val errorDetail: String? = null,
)

class AuthViewModel(private val auth: AuthRepository) : ViewModel() {

    private val _state = MutableStateFlow(AuthUiState())
    val state: StateFlow<AuthUiState> = _state.asStateFlow()

    fun submit(idToken: String) {
        if (_state.value.loading) return
        if (idToken.isBlank()) {
            _state.value = AuthUiState(error = AuthError.InvalidCredentials)
            return
        }
        _state.value = AuthUiState(loading = true)
        viewModelScope.launch {
            try {
                auth.signInWithGoogle(idToken)
                _state.update { it.copy(loading = false) }
            } catch (e: AuthException) {
                _state.update { it.copy(loading = false, error = e.error, errorDetail = e.detail) }
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.value = AuthUiState(error = AuthError.Unknown)
            }
        }
    }
}
