// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IInsuranceOracle} from "../interfaces/IInsuranceOracle.sol";
import {IAggregatorV3} from "../interfaces/IAggregatorV3.sol";
import {Types} from "../libraries/Types.sol";
import {
    InvalidOracleAnswer,
    InvalidRiskId,
    InvalidTimeWindow,
    OracleResultMissing,
    OracleResultStale,
    ZeroAddress
} from "../libraries/Errors.sol";

/// @title ChainlinkPriceFeedOracle
/// @notice Chainlink-compatible adapter for price-threshold parametric risks.
contract ChainlinkPriceFeedOracle is AccessControl, IInsuranceOracle {
    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant ORACLE_MANAGER_ROLE = keccak256("ORACLE_MANAGER_ROLE");

    struct FeedRiskConfig {
        bool exists;
        address feed;
        Types.TriggerDirection direction;
        int256 triggerValue;
        uint48 stalenessTolerance;
    }

    mapping(bytes32 riskId => FeedRiskConfig config) public feedRiskConfigs;

    event FeedRiskRegistered(
        bytes32 indexed riskId,
        address indexed feed,
        Types.TriggerDirection direction,
        int256 triggerValue,
        uint48 stalenessTolerance
    );

    /// @notice Initializes the adapter and grants admin/oracle-manager roles.
    /// @param admin Address receiving adapter roles.
    constructor(address admin) {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(ADMIN_ROLE, admin);
        _grantRole(ORACLE_MANAGER_ROLE, admin);
    }

    /// @notice Registers an immutable feed configuration for a risk ID.
    /// @param riskId Deterministic risk identifier.
    /// @param feed Chainlink-compatible feed.
    /// @param direction Trigger comparison direction.
    /// @param triggerValue Threshold in feed answer units.
    /// @param stalenessTolerance Maximum age for latest feed data.
    function registerRisk(
        bytes32 riskId,
        address feed,
        Types.TriggerDirection direction,
        int256 triggerValue,
        uint48 stalenessTolerance
    ) external onlyRole(ORACLE_MANAGER_ROLE) {
        if (riskId == bytes32(0)) revert InvalidRiskId();
        if (feed == address(0)) revert ZeroAddress();
        if (stalenessTolerance == 0) revert InvalidTimeWindow();
        if (feedRiskConfigs[riskId].exists) revert InvalidRiskId();

        feedRiskConfigs[riskId] = FeedRiskConfig({
            exists: true,
            feed: feed,
            direction: direction,
            triggerValue: triggerValue,
            stalenessTolerance: stalenessTolerance
        });

        emit FeedRiskRegistered(riskId, feed, direction, triggerValue, stalenessTolerance);
    }

    /// @notice Reads the latest feed answer and derives a finalized risk result.
    /// @param riskId Deterministic risk identifier.
    /// @return result Derived risk result.
    function getRiskResult(bytes32 riskId) external view returns (RiskResult memory result) {
        FeedRiskConfig memory config = feedRiskConfigs[riskId];
        if (!config.exists) return result;

        (uint80 roundId, int256 answer,, uint256 updatedAt, uint80 answeredInRound) =
            IAggregatorV3(config.feed).latestRoundData();

        if (roundId == 0 || answeredInRound < roundId || updatedAt == 0) revert OracleResultMissing();
        if (answer <= 0) revert InvalidOracleAnswer();
        if (block.timestamp > updatedAt + config.stalenessTolerance) revert OracleResultStale();

        bool triggered = config.direction == Types.TriggerDirection.BelowOrEqual
            ? answer <= config.triggerValue
            : answer >= config.triggerValue;

        result = RiskResult({
            exists: true,
            finalized: true,
            triggered: triggered,
            observedAt: _toUint48(updatedAt),
            reportedAt: _toUint48(block.timestamp),
            dataHash: keccak256(abi.encode(config.feed, roundId, answer, updatedAt)),
            observedValue: answer
        });
    }

    /// @notice Returns the decimals reported by a feed.
    /// @param feed Chainlink-compatible feed.
    function getFeedDecimals(address feed) external view returns (uint8) {
        if (feed == address(0)) revert ZeroAddress();
        return IAggregatorV3(feed).decimals();
    }

    function _toUint48(uint256 value) internal pure returns (uint48) {
        if (value > type(uint48).max) revert InvalidTimeWindow();
        return uint48(value);
    }
}
