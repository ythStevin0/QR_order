package com.qrorder.identity.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record LoginRequest(
        @NotBlank(message = "Username cannot be blank")
        @Size(max = 50) String username,

        @NotBlank(message = "Password cannot be blank")
        @Size(max = 72) String password
) {}
