// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {
    FinalizedResultCannotBeOverwritten,
    InvalidDataHash,
    InvalidRiskId,
    OracleResultMissing
} from "../../src/libraries/Errors.sol";

contract ManualResultOracleTest is BaseInsuranceTest {
    function testAuthorizedOracleCanSubmitAndFinalizeResult() public {
        bytes32 riskId = keccak256("risk");
        vm.prank(oracleReporter);
        oracle.submitResult(riskId, true, uint48(block.timestamp), keccak256("data"), 98_000_000, false);

        vm.prank(oracleReporter);
        oracle.finalizeResult(riskId);

        assertTrue(oracle.getRiskResult(riskId).finalized);
    }

    function testUnauthorizedOracleCannotSubmit() public {
        vm.prank(attacker);
        vm.expectRevert();
        oracle.submitResult(keccak256("risk"), true, uint48(block.timestamp), keccak256("data"), 1, true);
    }

    function testRejectsZeroRiskAndDataHash() public {
        vm.prank(oracleReporter);
        vm.expectRevert(InvalidRiskId.selector);
        oracle.submitResult(bytes32(0), true, uint48(block.timestamp), keccak256("data"), 1, true);

        vm.prank(oracleReporter);
        vm.expectRevert(InvalidDataHash.selector);
        oracle.submitResult(keccak256("risk"), true, uint48(block.timestamp), bytes32(0), 1, true);
    }

    function testCannotOverwriteFinalizedResult() public {
        bytes32 riskId = keccak256("risk");
        vm.prank(oracleReporter);
        oracle.submitResult(riskId, true, uint48(block.timestamp), keccak256("data"), 1, true);

        vm.prank(oracleReporter);
        vm.expectRevert(FinalizedResultCannotBeOverwritten.selector);
        oracle.submitResult(riskId, false, uint48(block.timestamp), keccak256("other"), 2, true);
    }

    function testCannotFinalizeMissingResult() public {
        vm.prank(oracleReporter);
        vm.expectRevert(OracleResultMissing.selector);
        oracle.finalizeResult(keccak256("missing"));
    }
}
