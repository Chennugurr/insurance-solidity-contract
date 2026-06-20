// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {IInsuranceOracle} from "../interfaces/IInsuranceOracle.sol";
import {
    FinalizedResultCannotBeOverwritten,
    InvalidDataHash,
    InvalidRiskId,
    InvalidTimeWindow,
    OracleResultMissing,
    ZeroAddress
} from "../libraries/Errors.sol";

/// @title ManualResultOracle
/// @notice Role-gated oracle for local, testnet, and deterministic simulations.
contract ManualResultOracle is AccessControl, Pausable, IInsuranceOracle {
    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant ORACLE_ROLE = keccak256("ORACLE_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    mapping(bytes32 riskId => RiskResult result) private _results;

    event OracleResultSubmitted(
        bytes32 indexed riskId,
        bool triggered,
        uint48 observedAt,
        bytes32 dataHash,
        int256 observedValue,
        bool finalized
    );
    event OracleResultFinalized(bytes32 indexed riskId);

    /// @notice Initializes the manual oracle and grants admin/oracle roles.
    /// @param admin Address receiving oracle roles.
    constructor(address admin) {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(ADMIN_ROLE, admin);
        _grantRole(ORACLE_ROLE, admin);
        _grantRole(PAUSER_ROLE, admin);
    }

    /// @notice Submits or updates a non-finalized risk result.
    /// @param riskId Deterministic risk identifier.
    /// @param triggered Whether the parametric trigger occurred.
    /// @param observedAt Timestamp of the objective observation.
    /// @param dataHash Hash of off-chain source data/evidence.
    /// @param observedValue Observed price/index value.
    /// @param finalized Whether the result is final.
    function submitResult(
        bytes32 riskId,
        bool triggered,
        uint48 observedAt,
        bytes32 dataHash,
        int256 observedValue,
        bool finalized
    ) external onlyRole(ORACLE_ROLE) whenNotPaused {
        if (riskId == bytes32(0)) revert InvalidRiskId();
        if (observedAt == 0) revert InvalidTimeWindow();
        if (dataHash == bytes32(0)) revert InvalidDataHash();
        if (_results[riskId].finalized) revert FinalizedResultCannotBeOverwritten();

        _results[riskId] = RiskResult({
            exists: true,
            finalized: finalized,
            triggered: triggered,
            observedAt: observedAt,
            reportedAt: uint48(block.timestamp),
            dataHash: dataHash,
            observedValue: observedValue
        });

        emit OracleResultSubmitted(riskId, triggered, observedAt, dataHash, observedValue, finalized);
    }

    /// @notice Finalizes an existing non-finalized result.
    /// @param riskId Deterministic risk identifier.
    function finalizeResult(bytes32 riskId) external onlyRole(ORACLE_ROLE) whenNotPaused {
        RiskResult storage result = _results[riskId];
        if (!result.exists) revert OracleResultMissing();
        if (result.finalized) revert FinalizedResultCannotBeOverwritten();

        result.finalized = true;
        result.reportedAt = uint48(block.timestamp);
        emit OracleResultFinalized(riskId);
    }

    /// @notice Returns a risk result, or a zero-value result if not submitted.
    /// @param riskId Deterministic risk identifier.
    function getRiskResult(bytes32 riskId) external view returns (RiskResult memory result) {
        result = _results[riskId];
    }

    /// @notice Pauses oracle submissions and finalization.
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @notice Unpauses oracle submissions and finalization.
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }
}
