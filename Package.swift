// swift-tools-version: 5.9
//
//  Package.swift
//  FontAnimations
//
//  Created by Tom Bastable on 19/05/2026.
//

import PackageDescription

let package = Package(
    name: "FontAnimations",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name:    "FontAnimations",
            targets: ["FontAnimations"]
        )
    ],
    targets: [
        .target(
            name: "FontAnimations",
            path: "Sources/FontAnimations"
        ),
        .testTarget(
            name:         "FontAnimationsTests",
            dependencies: ["FontAnimations"],
            path:         "Tests/FontAnimationsTests"
        )
    ]
)
