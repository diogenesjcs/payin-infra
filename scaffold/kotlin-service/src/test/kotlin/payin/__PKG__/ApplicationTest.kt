package payin.__PKG__

import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.security.core.authority.SimpleGrantedAuthority
import org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get

@SpringBootTest
@AutoConfigureMockMvc
class ApplicationTest(
    @param:Autowired private val mvc: MockMvc,
) {
    @Test
    fun `ping exige token com o escopo`() {
        val scoped = jwt().authorities(SimpleGrantedAuthority("SCOPE_platform:ping"))
        mvc.get("/v1/ping") { with(scoped) }.andExpect { status { isOk() } }
        mvc.get("/v1/ping") { with(jwt()) }.andExpect { status { isForbidden() } }
        mvc.get("/v1/ping").andExpect { status { isUnauthorized() } }
    }
}
