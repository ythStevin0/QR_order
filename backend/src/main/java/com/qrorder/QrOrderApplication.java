package com.qrorder;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.cache.annotation.EnableCaching;

@SpringBootApplication(exclude = org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration.class)
@EnableCaching
@org.springframework.scheduling.annotation.EnableScheduling
public class QrOrderApplication {

    public static void main(String[] args) {
        SpringApplication.run(QrOrderApplication.class, args);
    }
}
