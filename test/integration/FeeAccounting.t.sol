// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {InsufficientAvailableReserve} from "../../src/libraries/Errors.sol";

contract FeeAccountingTest is BaseInsuranceTest {
    function testFeeAccrualWithdrawalDoesNotChangeClaimReserve() public {
        buyDefaultPolicy(user);
        uint256 claimReserveBefore = pool.getClaimReserveBalance();
        uint256 fees = pool.accruedProtocolFees();

        vm.prank(treasury);
        pool.withdrawProtocolFees(treasury, fees);

        assertEq(pool.getClaimReserveBalance(), claimReserveBefore);
        assertEq(pool.accruedProtocolFees(), 0);
        assertLe(pool.getTotalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function testExcessReserveWithdrawalLeavesLockedCoverageSolvent() public {
        buyDefaultPolicy(user);
        uint256 available = pool.getAvailableReserve();

        vm.prank(insurer);
        pool.withdrawExcessReserve(insurer, available);

        assertEq(pool.getAvailableReserve(), 0);
        assertEq(pool.getClaimReserveBalance(), pool.getTotalLockedCoverage());

        vm.prank(insurer);
        vm.expectRevert(InsufficientAvailableReserve.selector);
        pool.withdrawExcessReserve(insurer, 1);
    }
}
