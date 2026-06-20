// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title BpsMath
/// @notice Basis-point math helpers for premium and fee calculations.
library BpsMath {
    uint256 internal constant BPS_DENOMINATOR = 10_000;

    /// @notice Multiplies an amount by a basis-point rate.
    /// @param amount Amount in smallest token units.
    /// @param bps Basis-point rate where 10,000 is 100%.
    /// @return result The rounded-down product.
    function mulBps(uint256 amount, uint256 bps) internal pure returns (uint256 result) {
        result = amount * bps / BPS_DENOMINATOR;
    }
}
