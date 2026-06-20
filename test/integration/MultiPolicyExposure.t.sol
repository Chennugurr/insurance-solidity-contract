// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";

contract MultiPolicyExposureTest is BaseInsuranceTest {
    function testMultiplePoliciesTrackExposureAcrossSettlements() public {
        uint256 p1 = buyDefaultPolicy(user);
        vm.prank(user2);
        uint256 p2 = core.buyPolicy(
            productId,
            COVERAGE_AMOUNT,
            uint48(block.timestamp + 2 hours),
            uint48(block.timestamp + 3 days),
            keccak256("second-risk-ref")
        );
        uint256 p3 = buyPolicy(user, 200 * USDT, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 3 days));

        assertEq(pool.getTotalLockedCoverage(), 400 * USDT);
        assertEq(pool.getActiveExposureByProduct(productId), 400 * USDT);

        submitManualResult(p1, true, true);
        warpIntoCoverage(p1);
        vm.prank(user);
        core.claim(p1);

        submitManualResult(p2, false, true);
        warpIntoCoverage(p2);
        vm.prank(user2);
        core.claim(p2);

        assertEq(pool.getTotalLockedCoverage(), 200 * USDT);
        assertEq(pool.getActiveExposureByProduct(productId), 200 * USDT);
        assertEq(uint256(core.getPolicyStatus(p3)), uint256(Types.PolicyStatus.Active));

        Types.Policy memory policy3 = core.getPolicy(p3);
        vm.warp(policy3.endTime + registry.getProduct(productId).claimWindow + 1);
        core.expirePolicy(p3);
        assertEq(pool.getTotalLockedCoverage(), 0);
    }
}
