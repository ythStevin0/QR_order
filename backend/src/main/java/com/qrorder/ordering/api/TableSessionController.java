package com.qrorder.ordering.api;

import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import com.qrorder.ordering.application.TableSessions;
import com.qrorder.shared.dto.WebResponse;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/outlets/{outletId}")
public class TableSessionController {
    private final TableSessions sessions;

    public TableSessionController(TableSessions sessions) {
        this.sessions = sessions;
    }

    @GetMapping("/table-codes")
    public ResponseEntity<WebResponse<List<TableSessions.TableCode>>> codes(
            @PathVariable long outletId, @AuthenticationPrincipal StaffPrincipal staff) {
        staff.require(outletId, StaffRole.CASHIER);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(WebResponse.success(sessions.codes(outletId)));
    }

    @PostMapping("/tables/{table}/open")
    public WebResponse<TableSessions.Visit> open(@PathVariable long outletId, @PathVariable String table,
            @RequestHeader(value = "X-Table-Code", required = false) String code,
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token) {
        return WebResponse.success(sessions.open(outletId, table, code, GuestAccess.digest(token)));
    }

    @PostMapping("/unpaid-orders/{id}/cancel")
    public ResponseEntity<Void> cancel(@PathVariable long outletId, @PathVariable UUID id,
            @AuthenticationPrincipal StaffPrincipal staff) {
        staff.require(outletId, StaffRole.CASHIER);
        sessions.cancelUnpaid(outletId, id, staff.username());
        return ResponseEntity.noContent().build();
    }
}
