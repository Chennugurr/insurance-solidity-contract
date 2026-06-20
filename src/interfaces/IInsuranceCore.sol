// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Types} from "../libraries/Types.sol";

/// @title IInsuranceCore
/// @notice User-facing policy lifecycle interface.
interface IInsuranceCore {
    function buyPolicy(
        uint256 productId,
        uint256 coverageAmount,
        uint48 startTime,
        uint48 endTime,
        bytes32 externalRefHash
    ) external returns (uint256 policyId);

    function submitClaim(uint256 policyId) external;

    function settleClaim(uint256 policyId) external;

    function claim(uint256 policyId) external;

    function expirePolicy(uint256 policyId) external;

    function cancelPolicy(uint256 policyId) external;

    function getPolicy(uint256 policyId) external view returns (Types.Policy memory policy);

    function getProduct(uint256 productId) external view returns (Types.Product memory product);

    function getPolicyStatus(uint256 policyId) external view returns (Types.PolicyStatus status);

    function isClaimable(uint256 policyId) external view returns (bool);

    function calculatePremium(uint256 productId, uint256 coverageAmount, uint48 duration)
        external
        view
        returns (uint256 grossPremium, uint256 protocolFee);

    function calculatePayout(uint256 policyId) external view returns (uint256);
}
