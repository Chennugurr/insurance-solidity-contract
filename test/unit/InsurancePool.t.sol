// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {
    InsufficientAvailableReserve,
    InsufficientReserve,
    PaymentTokenRescueBlocked,
    ZeroAddress,
    ZeroAmount
} from "../../src/libraries/Errors.sol";
import {MockUSDT} from "../mocks/MockUSDT.sol";

contract InsurancePoolTest is BaseInsuranceTest {
    function testFundReserveUpdatesBalance() public {
        uint256 beforeBalance = usdt.balanceOf(address(pool));
        fundReserve(1_000 * USDT);
        assertEq(usdt.balanceOf(address(pool)), beforeBalance + 1_000 * USDT);
    }

    function testFundReserveRequiresInsurerRoleAndNonzeroAmount() public {
        vm.prank(user);
        vm.expectRevert();
        pool.fundReserve(1);

        vm.prank(insurer);
        vm.expectRevert(ZeroAmount.selector);
        pool.fundReserve(0);
    }

    function testWithdrawExcessReserveCannotWithdrawLockedCoverage() public {
        buyDefaultPolicy(user);
        uint256 available = pool.getAvailableReserve();

        vm.prank(insurer);
        vm.expectRevert(InsufficientAvailableReserve.selector);
        pool.withdrawExcessReserve(insurer, available + 1);
    }

    function testWithdrawProtocolFees() public {
        buyDefaultPolicy(user);
        uint256 fees = pool.accruedProtocolFees();

        vm.prank(treasury);
        pool.withdrawProtocolFees(treasury, fees);

        assertEq(usdt.balanceOf(treasury), fees);
        assertEq(pool.accruedProtocolFees(), 0);
    }

    function testWithdrawProtocolFeesRejectsBadInputs() public {
        buyDefaultPolicy(user);
        vm.prank(treasury);
        vm.expectRevert(ZeroAddress.selector);
        pool.withdrawProtocolFees(address(0), 1);

        uint256 tooManyFees = pool.accruedProtocolFees() + 1;
        vm.prank(treasury);
        vm.expectRevert(InsufficientReserve.selector);
        pool.withdrawProtocolFees(treasury, tooManyFees);
    }

    function testRescueUnrelatedTokenButNotPaymentToken() public {
        MockUSDT other = new MockUSDT();
        other.mint(address(pool), 10 * USDT);

        pool.rescueToken(address(other), treasury, 10 * USDT);
        assertEq(other.balanceOf(treasury), 10 * USDT);

        vm.expectRevert(PaymentTokenRescueBlocked.selector);
        pool.rescueToken(address(usdt), treasury, 1);
    }
}
