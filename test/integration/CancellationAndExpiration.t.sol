// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";
import {ClaimAlreadySettled} from "../../src/libraries/Errors.sol";

contract CancellationAndExpirationTest is BaseInsuranceTest {
    function testCancellationRestoresBuyerAndAccounting() public {
        uint256 buyerStart = usdt.balanceOf(user);
        uint256 policyId = buyDefaultPolicy(user);

        vm.prank(user);
        core.cancelPolicy(policyId);

        assertEq(usdt.balanceOf(user), buyerStart);
        assertEq(pool.getTotalLockedCoverage(), 0);
        assertEq(pool.accruedProtocolFees(), 0);
        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Cancelled));
    }

    function testExpiredPolicyCannotClaim() public {
        uint256 policyId = buyDefaultPolicy(user);
        Types.Policy memory policy = core.getPolicy(policyId);
        vm.warp(policy.endTime + registry.getProduct(productId).claimWindow + 1);
        core.expirePolicy(policyId);

        vm.prank(user);
        vm.expectRevert(ClaimAlreadySettled.selector);
        core.claim(policyId);
    }
}
