// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IInsuranceOracle
/// @notice Oracle abstraction consumed by InsuranceCore.
interface IInsuranceOracle {
    struct RiskResult {
        bool exists;
        bool finalized;
        bool triggered;
        uint48 observedAt;
        uint48 reportedAt;
        bytes32 dataHash;
        int256 observedValue;
    }

    /// @notice Returns the final or current result for a risk identifier.
    /// @param riskId Deterministic risk identifier.
    /// @return result Oracle result data.
    function getRiskResult(bytes32 riskId) external view returns (RiskResult memory result);
}
