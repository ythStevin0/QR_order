package com.qrorder.shared.config;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.junit.jupiter.api.Assertions.*;

class TunnelClientFilterTest {
    private final TunnelClientFilter filter = new TunnelClientFilter();

    private MockHttpServletRequest request(String peer, String... values) {
        var request = new MockHttpServletRequest("POST", "/api/v1/auth/login");
        request.setRemoteAddr(peer);
        request.addHeader("X-Forwarded-For", "192.0.2.100");
        for (String value : values) request.addHeader("CF-Connecting-IP", value);
        return request;
    }

    @Test
    void usesOnlySingleCanonicalAddressFromLocalTunnel() throws Exception {
        for (String ip : new String[]{"192.0.2.21", "2001:db8::1"}) {
            var response = new MockHttpServletResponse();
            filter.doFilter(request("127.0.0.1", ip), response, (req, res) ->
                    res.getWriter().write(req.getRemoteAddr()));
            assertEquals(java.net.InetAddress.getByName(ip).getHostAddress(), response.getContentAsString());
            assertEquals("private, no-store", response.getHeader("Cache-Control"));
        }
    }

    @Test
    void rejectsNonLocalPeersAndAmbiguousHeaders() throws Exception {
        for (var request : java.util.List.of(request("192.0.2.1", "192.0.2.21"), request("127.0.0.1"),
                request("127.0.0.1", "host.invalid"), request("127.0.0.1", "999.0.0.1"),
                request("127.0.0.1", "192.0.2.1", "192.0.2.2"), request("127.0.0.1", "1.2.3.4, 1.2.3.5"))) {
            var response = new MockHttpServletResponse();
            filter.doFilter(request, response, (a, b) -> fail("Unexpected downstream request"));
            assertEquals("127.0.0.1".equals(request.getRemoteAddr()) ? 400 : 403, response.getStatus());
        }
    }
}
