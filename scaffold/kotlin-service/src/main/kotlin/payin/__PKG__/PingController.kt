package payin.__PKG__

import org.springframework.security.access.prepost.PreAuthorize
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController

/** Prova o esqueleto de ponta a ponta. Apague junto com a primeira feature. */
@RestController
class PingController {
    @GetMapping("/v1/ping")
    @PreAuthorize("hasAuthority('SCOPE_platform:ping')")
    fun ping() = mapOf("message" to "pong")
}
