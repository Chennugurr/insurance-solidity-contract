// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";
import {
    ClaimAlreadySettled,
    ClaimWindowClosed,
    InsufficientAvailableReserve,
    InvalidCoverageAmount,
    InvalidPolicyStatus,
    InvalidTimeWindow,
    NotPolicyholder,
    OracleObservationOutsideCoverage,
    OracleResultNotFinalized,
    PolicyNotActive
} from "../../src/libraries/Errors.sol";

contract InsuranceCoreTest is BaseInsuranceTest {
    function testBuyPolicyStoresFieldsAndLocksCoverage() public {
        uint256 policyId = buyDefaultPolicy(user);
        Types.Policy memory policy = core.getPolicy(policyId);

        assertEq(policy.id, policyId);
        assertEq(policy.policyholder, user);
        assertEq(policy.coverageAmount, COVERAGE_AMOUNT);
        assertEq(uint256(policy.status), uint256(Types.PolicyStatus.Active));
        assertEq(pool.getTotalLockedCoverage(), COVERAGE_AMOUNT);
        assertEq(pool.getActiveExposureByProduct(productId), COVERAGE_AMOUNT);
        assertEq(policy.premium, 5 * USDT);
        assertEq(policy.protocolFee, 500_000);
    }

    function testBuyPolicyRejectsInvalidInputs() public {
        vm.prank(user);
        vm.expectRevert(InvalidCoverageAmount.selector);
        core.buyPolicy(productId, 1, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 2 days), EXTERNAL_REF);

        vm.prank(user);
        vm.expectRevert(InvalidTimeWindow.selector);
        core.buyPolicy(
            productId, COVERAGE_AMOUNT, uint48(block.timestamp - 1), uint48(block.timestamp + 2 days), EXTERNAL_REF
        );
    }

    function testCannotBuyUndercollateralizedCoverage() public {
        vm.prank(insurer);
        pool.withdrawExcessReserve(insurer, pool.getAvailableReserve() - 50 * USDT);

        vm.prank(user);
        vm.expectRevert(InsufficientAvailableReserve.selector);
        core.buyPolicy(
            productId,
            COVERAGE_AMOUNT,
            uint48(block.timestamp + 1 hours),
            uint48(block.timestamp + 2 days),
            EXTERNAL_REF
        );
    }

    function testSubmitClaimRequiresPolicyholderAndActivePolicy() public {
        uint256 policyId = buyDefaultPolicy(user);
        warpIntoCoverage(policyId);

        vm.prank(attacker);
        vm.expectRevert(NotPolicyholder.selector);
        core.submitClaim(policyId);

        vm.prank(user);
        core.submitClaim(policyId);

        vm.prank(user);
        vm.expectRevert();
        core.submitClaim(policyId);
    }

    function testTriggeredClaimPaysCoverageAndReleasesLock() public {
        uint256 policyId = buyDefaultPolicy(user);
        submitManualResult(policyId, true, true);
        warpIntoCoverage(policyId);

        uint256 beforeBalance = usdt.balanceOf(user);
        vm.prank(user);
        core.claim(policyId);

        assertEq(usdt.balanceOf(user), beforeBalance + COVERAGE_AMOUNT);
        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Paid));
        assertEq(pool.getTotalLockedCoverage(), 0);
        assertEq(pool.getActiveExposureByProduct(productId), 0);
    }

    function testNonTriggeredClaimIsDenied() public {
        uint256 policyId = buyDefaultPolicy(user);
        submitManualResult(policyId, false, true);
        warpIntoCoverage(policyId);

        vm.prank(user);
        core.claim(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Denied));
        assertEq(pool.getTotalLockedCoverage(), 0);
    }

    function testCannotSettleUnfinalizedOrOutsideCoverageResult() public {
        uint256 policyId = buyDefaultPolicy(user);
        submitManualResult(policyId, true, false);
        warpIntoCoverage(policyId);

        vm.prank(user);
        core.submitClaim(policyId);
        vm.expectRevert(OracleResultNotFinalized.selector);
        core.settleClaim(policyId);

        uint256 policyId2 = buyDefaultPolicy(user2);
        Types.Policy memory policy = core.getPolicy(policyId2);
        vm.prank(oracleReporter);
        oracle.submitResult(policy.riskId, true, policy.endTime + 1, keccak256("late"), 1, true);
        warpIntoCoverage(policyId2);
        vm.prank(user2);
        core.submitClaim(policyId2);
        vm.expectRevert(OracleObservationOutsideCoverage.selector);
        core.settleClaim(policyId2);
    }

    function testCancelPolicyBeforeStartRefundsPremiumAndReleasesCoverage() public {
        uint256 userBalanceBefore = usdt.balanceOf(user);
        uint256 policyId = buyDefaultPolicy(user);
        Types.Policy memory policy = core.getPolicy(policyId);

        vm.prank(user);
        core.cancelPolicy(policyId);

        assertEq(usdt.balanceOf(user), userBalanceBefore);
        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Cancelled));
        assertEq(pool.getTotalLockedCoverage(), 0);
        assertEq(pool.accruedProtocolFees(), 0);

        vm.prank(user);
        vm.expectRevert(ClaimAlreadySettled.selector);
        core.claim(policy.id);
    }

    function testCannotCancelAfterStart() public {
        uint256 policyId = buyDefaultPolicy(user);
        warpIntoCoverage(policyId);
        vm.prank(user);
        vm.expectRevert(InvalidTimeWindow.selector);
        core.cancelPolicy(policyId);
    }

    function testExpirePolicyAfterClaimWindow() public {
        uint256 policyId = buyDefaultPolicy(user);
        Types.Policy memory policy = core.getPolicy(policyId);

        vm.expectRevert(ClaimWindowClosed.selector);
        core.expirePolicy(policyId);

        vm.warp(policy.endTime + registry.getProduct(productId).claimWindow + 1);
        core.expirePolicy(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Expired));
        assertEq(pool.getTotalLockedCoverage(), 0);
    }

    function testPauseBlocksPurchasesClaimsAndCancellation() public {
        uint256 policyId = buyDefaultPolicy(user);
        core.pause();

        vm.prank(user);
        vm.expectRevert();
        core.cancelPolicy(policyId);

        vm.prank(user2);
        vm.expectRevert();
        core.buyPolicy(
            productId,
            COVERAGE_AMOUNT,
            uint48(block.timestamp + 1 hours),
            uint48(block.timestamp + 2 days),
            EXTERNAL_REF
        );

        core.unpause();
        vm.prank(user);
        core.cancelPolicy(policyId);
    }

    function testRiskIdDependsOnProductAndWindow() public view {
        bytes32 a = core.computeRiskId(
            productId,
            address(oracle),
            address(0),
            Types.TriggerDirection.BelowOrEqual,
            99_000_000,
            uint48(block.timestamp + 1),
            uint48(block.timestamp + 2 days),
            EXTERNAL_REF
        );
        bytes32 b = core.computeRiskId(
            productId + 1,
            address(oracle),
            address(0),
            Types.TriggerDirection.BelowOrEqual,
            99_000_000,
            uint48(block.timestamp + 1),
            uint48(block.timestamp + 2 days),
            EXTERNAL_REF
        );
        assertNotEq(a, b);
    }
}
