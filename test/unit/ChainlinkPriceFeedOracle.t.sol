// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ChainlinkPriceFeedOracle} from "../../src/oracles/ChainlinkPriceFeedOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {InvalidOracleAnswer, OracleResultStale} from "../../src/libraries/Errors.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";

contract ChainlinkPriceFeedOracleTest is Test {
    ChainlinkPriceFeedOracle internal adapter;
    MockAggregatorV3 internal feed;

    function setUp() public {
        vm.warp(1_700_000_000);
        adapter = new ChainlinkPriceFeedOracle(address(this));
        feed = new MockAggregatorV3(8, 2_000e8);
    }

    function testReadsFeedAndTriggersBelowOrEqual() public {
        bytes32 riskId = keccak256("eth-down");
        adapter.registerRisk(riskId, address(feed), Types.TriggerDirection.BelowOrEqual, 2_100e8, 1 days);

        assertTrue(adapter.getRiskResult(riskId).triggered);
        assertEq(adapter.getRiskResult(riskId).observedValue, 2_000e8);
        assertEq(adapter.getFeedDecimals(address(feed)), 8);
    }

    function testReadsFeedAndTriggersAboveOrEqual() public {
        bytes32 riskId = keccak256("eth-up");
        adapter.registerRisk(riskId, address(feed), Types.TriggerDirection.AboveOrEqual, 1_900e8, 1 days);
        assertTrue(adapter.getRiskResult(riskId).triggered);
    }

    function testRejectsStaleAndInvalidAnswer() public {
        bytes32 staleRiskId = keccak256("stale");
        adapter.registerRisk(staleRiskId, address(feed), Types.TriggerDirection.AboveOrEqual, 1, 1 hours);
        vm.warp(block.timestamp + 2 hours);
        vm.expectRevert(OracleResultStale.selector);
        adapter.getRiskResult(staleRiskId);

        bytes32 invalidRiskId = keccak256("invalid");
        MockAggregatorV3 invalidFeed = new MockAggregatorV3(8, 0);
        adapter.registerRisk(invalidRiskId, address(invalidFeed), Types.TriggerDirection.AboveOrEqual, 1, 1 days);
        vm.expectRevert(InvalidOracleAnswer.selector);
        adapter.getRiskResult(invalidRiskId);
    }
}
