// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";
import {OracleObservationOutsideCoverage} from "../../src/libraries/Errors.sol";

contract InsuranceFuzzTest is BaseInsuranceTest {
    function testFuzz_BuyPolicyValidCoverage(uint96 coverageRaw, uint32 durationRaw) public {
        uint256 coverage = bound(uint256(coverageRaw), 10 * USDT, 1_000 * USDT);
        uint48 duration = uint48(bound(uint256(durationRaw), 1 days, 30 days));
        uint256 policyId =
            buyPolicy(user, coverage, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 1 hours + duration));

        assertEq(core.getPolicy(policyId).coverageAmount, coverage);
        assertEq(pool.getTotalLockedCoverage(), coverage);
        assertLe(pool.getTotalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function testFuzz_PremiumCalculation(uint96 coverageRaw) public view {
        uint256 coverage = bound(uint256(coverageRaw), 10 * USDT, 1_000 * USDT);
        (uint256 grossPremium, uint256 protocolFee) = core.calculatePremium(productId, coverage, 1 days);

        assertEq(grossPremium, coverage * 500 / 10_000);
        assertEq(protocolFee, grossPremium * 1_000 / 10_000);
        assertLe(protocolFee, grossPremium);
    }

    function testFuzz_OracleObservationMustBeInsideCoverage(uint32 offsetRaw) public {
        uint256 policyId = buyDefaultPolicy(user);
        Types.Policy memory policy = core.getPolicy(policyId);
        uint48 offset = uint48(bound(uint256(offsetRaw), 1, 30 days));

        vm.prank(oracleReporter);
        oracle.submitResult(policy.riskId, true, policy.endTime + offset, keccak256("outside"), 1, true);

        warpIntoCoverage(policyId);
        vm.prank(user);
        core.submitClaim(policyId);

        vm.expectRevert(OracleObservationOutsideCoverage.selector);
        core.settleClaim(policyId);
    }
}
