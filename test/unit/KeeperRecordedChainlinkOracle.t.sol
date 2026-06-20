// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IInsuranceOracle} from "../../src/interfaces/IInsuranceOracle.sol";
import {KeeperRecordedChainlinkOracle} from "../../src/oracles/KeeperRecordedChainlinkOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {
    FinalizedResultCannotBeOverwritten,
    InvalidOracleAnswer,
    InvalidRiskId,
    InvalidTimeWindow,
    OracleObservationOutsideCoverage,
    OracleResultMissing,
    OracleResultStale
} from "../../src/libraries/Errors.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";

contract KeeperRecordedChainlinkOracleTest is Test {
    KeeperRecordedChainlinkOracle internal adapter;
    MockAggregatorV3 internal feed;

    address internal admin = address(this);
    address internal manager = address(0xA11CE);
    address internal keeper = address(0xB0B);
    address internal attacker = address(0xBAD);

    bytes32 internal constant RISK_ID = keccak256("recorded-risk");
    uint48 internal startTime;
    uint48 internal endTime;

    function setUp() public {
        vm.warp(1_700_000_000);
        adapter = new KeeperRecordedChainlinkOracle(admin);
        feed = new MockAggregatorV3(8, 100_000_000);

        adapter.grantRole(adapter.ORACLE_MANAGER_ROLE(), manager);
        adapter.grantRole(adapter.KEEPER_ROLE(), keeper);

        startTime = uint48(block.timestamp + 1 hours);
        endTime = startTime + 2 days;
    }

    function testOnlyOracleManagerCanRegisterRisk() public {
        bytes32 managerRole = adapter.ORACLE_MANAGER_ROLE();

        vm.prank(attacker);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, attacker, managerRole)
        );
        _registerRisk(RISK_ID);

        vm.prank(manager);
        adapter.registerRisk(
            RISK_ID, address(feed), Types.TriggerDirection.BelowOrEqual, 99_000_000, startTime, endTime, 1 days
        );

        vm.prank(manager);
        vm.expectRevert(InvalidRiskId.selector);
        adapter.registerRisk(
            RISK_ID, address(feed), Types.TriggerDirection.BelowOrEqual, 99_000_000, startTime, endTime, 1 days
        );
    }

    function testOnlyKeeperCanRecordAndFinalizeObservations() public {
        bytes32 keeperRole = adapter.KEEPER_ROLE();

        _registerRisk(RISK_ID);
        vm.warp(startTime + 1);
        feed.setAnswer(100_000_000, block.timestamp);

        vm.prank(attacker);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, attacker, keeperRole)
        );
        adapter.recordLatest(RISK_ID);

        vm.prank(keeper);
        adapter.recordLatest(RISK_ID);

        vm.warp(endTime + 1);
        vm.prank(attacker);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, attacker, keeperRole)
        );
        adapter.finalizeNoTrigger(RISK_ID);
    }

    function testRejectsUnregisteredStaleNonPositiveAndOutOfWindowAnswers() public {
        vm.prank(keeper);
        vm.expectRevert(OracleResultMissing.selector);
        adapter.recordLatest(RISK_ID);

        _registerRisk(RISK_ID);

        vm.warp(startTime + 1);
        feed.setAnswer(100_000_000, block.timestamp - 2 days);
        vm.prank(keeper);
        vm.expectRevert(OracleResultStale.selector);
        adapter.recordLatest(RISK_ID);

        feed.setAnswer(0, block.timestamp);
        vm.prank(keeper);
        vm.expectRevert(InvalidOracleAnswer.selector);
        adapter.recordLatest(RISK_ID);

        feed.setAnswer(100_000_000, startTime - 1);
        vm.prank(keeper);
        vm.expectRevert(OracleObservationOutsideCoverage.selector);
        adapter.recordLatest(RISK_ID);

        feed.setAnswer(100_000_000, endTime + 1);
        vm.prank(keeper);
        vm.expectRevert(OracleObservationOutsideCoverage.selector);
        adapter.recordLatest(RISK_ID);
    }

    function testTriggeredObservationFinalizesImmediatelyAndCannotBeOverwritten() public {
        _registerRisk(RISK_ID);
        vm.warp(startTime + 1);
        feed.setAnswer(98_000_000, block.timestamp);

        vm.prank(keeper);
        adapter.recordLatest(RISK_ID);

        IInsuranceOracle.RiskResult memory result = adapter.getRiskResult(RISK_ID);
        assertTrue(result.exists);
        assertTrue(result.finalized);
        assertTrue(result.triggered);
        assertEq(result.observedAt, block.timestamp);
        assertEq(result.observedValue, 98_000_000);

        feed.setAnswer(100_000_000, block.timestamp + 1);
        vm.prank(keeper);
        vm.expectRevert(FinalizedResultCannotBeOverwritten.selector);
        adapter.recordLatest(RISK_ID);
    }

    function testNonTriggerFinalizationRequiresEndTimeAndRecordedObservation() public {
        _registerRisk(RISK_ID);

        vm.warp(endTime + 1);
        vm.prank(keeper);
        vm.expectRevert(OracleResultMissing.selector);
        adapter.finalizeNoTrigger(RISK_ID);

        vm.warp(startTime + 1);
        feed.setAnswer(100_000_000, block.timestamp);
        vm.prank(keeper);
        adapter.recordLatest(RISK_ID);

        IInsuranceOracle.RiskResult memory result = adapter.getRiskResult(RISK_ID);
        assertTrue(result.exists);
        assertFalse(result.finalized);
        assertFalse(result.triggered);

        vm.prank(keeper);
        vm.expectRevert(InvalidTimeWindow.selector);
        adapter.finalizeNoTrigger(RISK_ID);

        vm.warp(endTime + 1);
        vm.prank(keeper);
        adapter.finalizeNoTrigger(RISK_ID);

        result = adapter.getRiskResult(RISK_ID);
        assertTrue(result.finalized);
        assertFalse(result.triggered);
    }

    function _registerRisk(bytes32 riskId) internal {
        adapter.registerRisk(
            riskId, address(feed), Types.TriggerDirection.BelowOrEqual, 99_000_000, startTime, endTime, 1 days
        );
    }
}
