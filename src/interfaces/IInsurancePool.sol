// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IInsurancePool
/// @notice Reserve pool and token-custody interface used by InsuranceCore.
interface IInsurancePool {
    function fundReserve(uint256 amount) external;

    function withdrawExcessReserve(address to, uint256 amount) external;

    function withdrawProtocolFees(address to, uint256 amount) external;

    function collectPremiumFrom(address payer, uint256 grossPremium, uint256 protocolFee) external;

    function lockCoverage(uint256 productId, uint256 coverageAmount, uint256 productMaxActiveExposure) external;

    function releaseCoverage(uint256 productId, uint256 coverageAmount) external;

    function releaseAndPay(uint256 productId, address to, uint256 coverageAmount) external;

    function releaseAndRefund(
        uint256 productId,
        address to,
        uint256 coverageAmount,
        uint256 refundAmount,
        uint256 protocolFeeRefund
    ) external;

    function getTokenBalance() external view returns (uint256);

    function getClaimReserveBalance() external view returns (uint256);

    function getAvailableReserve() external view returns (uint256);

    function getTotalLockedCoverage() external view returns (uint256);

    function getActiveExposureByProduct(uint256 productId) external view returns (uint256);

    function accruedProtocolFees() external view returns (uint256);
}
