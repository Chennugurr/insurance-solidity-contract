// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {InsurancePool} from "../src/InsurancePool.sol";

contract FundReserve is Script {
    function run() external {
        InsurancePool pool = InsurancePool(vm.envAddress("INSURANCE_POOL"));
        IERC20 token = IERC20(vm.envAddress("PAYMENT_TOKEN"));
        uint256 amount = vm.envOr("RESERVE_AMOUNT", uint256(10_000e6));

        vm.startBroadcast();
        token.approve(address(pool), amount);
        pool.fundReserve(amount);
        vm.stopBroadcast();

        console2.log("Funded reserve", amount);
    }
}
