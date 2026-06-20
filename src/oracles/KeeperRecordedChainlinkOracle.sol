// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {IInsuranceOracle} from "../interfaces/IInsuranceOracle.sol";
import {IAggregatorV3} from "../interfaces/IAggregatorV3.sol";
import {Types} from "../libraries/Types.sol";
import {
    FinalizedResultCannotBeOverwritten,
    InvalidOracleAnswer,
    InvalidRiskId,
    InvalidTimeWindow,
    OracleObservationOutsideCoverage,
    OracleResultMissing,
    OracleResultStale,
    ZeroAddress
} from "../libraries/Errors.sol";

/// @title KeeperRecordedChainlinkOracle
/// @notice Records Chainlink feed observations during a risk window so claims settle from stored in-window data.
contract KeeperRecordedChainlinkOracle is AccessControl, Pausable, IInsuranceOracle {
    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant ORACLE_MANAGER_ROLE = keccak256("ORACLE_MANAGER_ROLE");
    bytes32 public constant KEEPER_ROLE = keccak256("KEEPER_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    struct RecordedRiskConfig {
        bool exists;
        address feed;
        Types.TriggerDirection direction;
        int256 triggerValue;
        uint48 startTime;
        uint48 endTime;
        uint48 stalenessTolerance;
    }

    mapping(bytes32 riskId => RecordedRiskConfig config) public riskConfigs;
    mapping(bytes32 riskId => RiskResult result) private _results;

    event RecordedRiskRegistered(
        bytes32 indexed riskId,
        address indexed feed,
        Types.TriggerDirection direction,
        int256 triggerValue,
        uint48 startTime,
        uint48 endTime,
        uint48 stalenessTolerance
    );
    event ObservationRecorded(
        bytes32 indexed riskId, bool triggered, uint48 observedAt, bytes32 dataHash, int256 observedValue
    );
    event RecordedRiskFinalized(bytes32 indexed riskId, bool triggered);

    /// @notice Initializes the recorded oracle and grants admin/operator roles.
    /// @param admin Address receiving admin, oracle-manager, keeper, and pauser roles.
    constructor(address admin) {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(ADMIN_ROLE, admin);
        _grantRole(ORACLE_MANAGER_ROLE, admin);
        _grantRole(KEEPER_ROLE, admin);
        _grantRole(PAUSER_ROLE, admin);
    }

    /// @notice Registers an immutable Chainlink-backed risk window.
    function registerRisk(
        bytes32 riskId,
        address feed,
        Types.TriggerDirection direction,
        int256 triggerValue,
        uint48 startTime,
        uint48 endTime,
        uint48 stalenessTolerance
    ) external onlyRole(ORACLE_MANAGER_ROLE) {
        if (riskId == bytes32(0)) revert InvalidRiskId();
        if (feed == address(0)) revert ZeroAddress();
        if (endTime <= startTime || stalenessTolerance == 0) revert InvalidTimeWindow();
        if (riskConfigs[riskId].exists) revert InvalidRiskId();

        riskConfigs[riskId] = RecordedRiskConfig({
            exists: true,
            feed: feed,
            direction: direction,
            triggerValue: triggerValue,
            startTime: startTime,
            endTime: endTime,
            stalenessTolerance: stalenessTolerance
        });

        emit RecordedRiskRegistered(riskId, feed, direction, triggerValue, startTime, endTime, stalenessTolerance);
    }

    /// @notice Records the latest feed answer for a risk. A triggered observation finalizes immediately.
    /// @param riskId Deterministic risk identifier.
    function recordLatest(bytes32 riskId) external onlyRole(KEEPER_ROLE) whenNotPaused {
        RecordedRiskConfig memory config = riskConfigs[riskId];
        if (!config.exists) revert OracleResultMissing();
        if (_results[riskId].finalized) revert FinalizedResultCannotBeOverwritten();

        (uint80 roundId, int256 answer,, uint256 updatedAt, uint80 answeredInRound) =
            IAggregatorV3(config.feed).latestRoundData();

        if (roundId == 0 || answeredInRound < roundId || updatedAt == 0) revert OracleResultMissing();
        if (answer <= 0) revert InvalidOracleAnswer();
        if (block.timestamp > updatedAt + config.stalenessTolerance) revert OracleResultStale();
        if (updatedAt < config.startTime || updatedAt > config.endTime) revert OracleObservationOutsideCoverage();

        bool triggered = config.direction == Types.TriggerDirection.BelowOrEqual
            ? answer <= config.triggerValue
            : answer >= config.triggerValue;
        bytes32 dataHash = keccak256(abi.encode(config.feed, roundId, answer, updatedAt));

        _results[riskId] = RiskResult({
            exists: true,
            finalized: triggered,
            triggered: triggered,
            observedAt: _toUint48(updatedAt),
            reportedAt: _toUint48(block.timestamp),
            dataHash: dataHash,
            observedValue: answer
        });

        emit ObservationRecorded(riskId, triggered, _toUint48(updatedAt), dataHash, answer);
        if (triggered) emit RecordedRiskFinalized(riskId, true);
    }

    /// @notice Finalizes a recorded non-trigger result after the risk window ends.
    /// @param riskId Deterministic risk identifier.
    function finalizeNoTrigger(bytes32 riskId) external onlyRole(KEEPER_ROLE) whenNotPaused {
        RecordedRiskConfig memory config = riskConfigs[riskId];
        if (!config.exists) revert OracleResultMissing();
        if (block.timestamp <= config.endTime) revert InvalidTimeWindow();

        RiskResult storage result = _results[riskId];
        if (!result.exists) revert OracleResultMissing();
        if (result.finalized) revert FinalizedResultCannotBeOverwritten();
        if (result.triggered) revert FinalizedResultCannotBeOverwritten();

        result.finalized = true;
        result.reportedAt = _toUint48(block.timestamp);
        emit RecordedRiskFinalized(riskId, false);
    }

    /// @notice Returns the stored risk result, or a zero-value result if no observation exists.
    function getRiskResult(bytes32 riskId) external view returns (RiskResult memory result) {
        result = _results[riskId];
    }

    /// @notice Pauses recording and finalization.
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @notice Unpauses recording and finalization.
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    function _toUint48(uint256 value) internal pure returns (uint48) {
        if (value > type(uint48).max) revert InvalidTimeWindow();
        return uint48(value);
    }
}
