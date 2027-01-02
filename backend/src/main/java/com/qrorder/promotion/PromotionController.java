package com.qrorder.promotion;

import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import com.qrorder.shared.dto.WebResponse;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1")
public class PromotionController {
    private static final String ADMIN = "/admin/outlets/{outlet}/promotions";
    private final Promotions promotions;
    private final CheckoutSlots slots;

    public PromotionController(Promotions promotions, CheckoutSlots slots) {
        this.promotions = promotions;
        this.slots = slots;
    }

    public record PublicOffer(String name, int percentOff, long minimum, long discountCap,
                              java.time.Instant endsAt, java.util.Set<Long> menuIds) {}

    @GetMapping("/outlets/{outlet}/promotions")
    public WebResponse<List<PublicOffer>> available(@PathVariable long outlet) {
        try (var slot = slots.preview()) {
            return WebResponse.success(promotions.available(outlet).stream()
                    .map(o -> new PublicOffer(o.name(), o.percentOff(), o.minimum(), o.discountCap(),
                            o.endsAt(), o.menuIds())).toList());
        }
    }

    @GetMapping(ADMIN)
    public WebResponse<List<Promotions.Offer>> list(@AuthenticationPrincipal StaffPrincipal staff,
                                                   @PathVariable long outlet, @RequestParam(required = false) Long before) {
        staff.require(outlet, StaffRole.ADMIN);
        return WebResponse.success(promotions.history(outlet, before));
    }

    @PostMapping(ADMIN)
    public WebResponse<Long> create(@AuthenticationPrincipal StaffPrincipal staff, @PathVariable long outlet,
                                    @Valid @RequestBody Promotions.Draft draft) {
        staff.require(outlet, StaffRole.ADMIN);
        return WebResponse.success(promotions.create(outlet, staff.staffId(), draft));
    }

    @PutMapping(ADMIN + "/{id}/enabled")
    public WebResponse<Boolean> toggle(@AuthenticationPrincipal StaffPrincipal staff, @PathVariable long outlet,
                                       @PathVariable long id, @RequestParam boolean enabled) {
        staff.require(outlet, StaffRole.ADMIN);
        promotions.setEnabled(outlet, id, enabled);
        return WebResponse.success(enabled);
    }
}
