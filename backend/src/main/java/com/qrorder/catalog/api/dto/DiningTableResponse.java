package com.qrorder.catalog.api.dto;

import com.qrorder.catalog.domain.DiningTable;

public record DiningTableResponse(
        Long id,
        Long outletId,
        String tableNumber,
        boolean active
) {
    public static DiningTableResponse from(DiningTable table) {
        return new DiningTableResponse(
                table.getId(),
                table.getOutlet().getId(),
                table.getTableNumber(),
                table.isActive()
        );
    }
}
