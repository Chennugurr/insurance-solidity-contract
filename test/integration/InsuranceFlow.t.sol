// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";

contract InsuranceFlowTest is BaseInsuranceTest {
    function testScenarioSuccessfulPayout() public {
        uint256 policyId = buyDefaultPolicy(user);
        submitManualResult(policyId, true, true);
        warpIntoCoverage(policyId);

        vm.prank(user);
        core.submitClaim(policyId);
        core.settleClaim(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Paid));
        assertEq(pool.getTotalLockedCoverage(), 0);
        assertLe(pool.getTotalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function testScenarioNoTriggerDeniesAndReleasesReserve() public {
        uint256 policyId = buyDefaultPolicy(user);
        submitManualResult(policyId, false, true);
        warpIntoCoverage(policyId);

        vm.prank(user);
        core.claim(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Denied));
        assertEq(pool.getTotalLockedCoverage(), 0);
        assertEq(pool.getActiveExposureByProduct(productId), 0);
    }
}
