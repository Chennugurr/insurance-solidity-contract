// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Types
/// @notice Shared structs and enums for the parametric insurance protocol.
library Types {
    enum PolicyStatus {
        None,
        Active,
        ClaimSubmitted,
        Paid,
        Denied,
        Expired,
        Cancelled
    }

    enum TriggerDirection {
        BelowOrEqual,
        AboveOrEqual
    }

    enum PricingModel {
        FlatRate,
        DurationTiered
    }

    struct PremiumTier {
        uint48 maxDuration;
        uint256 annualRateBps;
    }

    struct Policy {
        uint256 id;
        uint256 productId;
        address policyholder;
        bytes32 riskId;
        bytes32 termsHash;
        uint256 premium;
        uint256 protocolFee;
        uint256 coverageAmount;
        uint48 startTime;
        uint48 endTime;
        uint48 purchasedAt;
        uint48 claimedAt;
        uint48 settledAt;
        PolicyStatus status;
    }

    struct Product {
        uint256 id;
        bool active;
        bytes32 name;
        address oracle;
        address riskSource;
        uint256 minCoverageAmount;
        uint256 maxCoverageAmount;
        uint256 premiumRateBps;
        uint256 protocolFeeRateBps;
        uint48 minDuration;
        uint48 maxDuration;
        uint48 claimWindow;
        uint48 oracleStalenessTolerance;
        uint256 maxActiveExposure;
        TriggerDirection triggerDirection;
        PricingModel pricingModel;
        int256 triggerValue;
    }

    struct ProductConfig {
        bytes32 name;
        address oracle;
        address riskSource;
        uint256 minCoverageAmount;
        uint256 maxCoverageAmount;
        uint256 premiumRateBps;
        uint256 protocolFeeRateBps;
        uint48 minDuration;
        uint48 maxDuration;
        uint48 claimWindow;
        uint48 oracleStalenessTolerance;
        uint256 maxActiveExposure;
        TriggerDirection triggerDirection;
        PricingModel pricingModel;
        int256 triggerValue;
    }
}
