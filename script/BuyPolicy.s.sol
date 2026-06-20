// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";

contract BuyPolicy is Script {
    function run() external {
        InsuranceCore core = InsuranceCore(vm.envAddress("INSURANCE_CORE"));
        IERC20 token = IERC20(vm.envAddress("PAYMENT_TOKEN"));
        address pool = vm.envAddress("INSURANCE_POOL");
        uint256 productId = vm.envOr("PRODUCT_ID", uint256(1));
        uint256 coverage = vm.envOr("COVERAGE_AMOUNT", uint256(100e6));
        uint48 startTime = uint48(vm.envOr("START_TIME", block.timestamp + 1 hours));
        uint48 endTime = uint48(vm.envOr("END_TIME", block.timestamp + 2 days));
        bytes32 externalRefHash = keccak256(bytes(vm.envOr("EXTERNAL_REF", string("script-demo"))));

        (uint256 premium,) = core.calculatePremium(productId, coverage, endTime - startTime);

        vm.startBroadcast();
        token.approve(pool, premium);
        uint256 policyId = core.buyPolicy(productId, coverage, startTime, endTime, externalRefHash);
        vm.stopBroadcast();

        console2.log("Policy purchased", policyId);
        console2.log("Premium", premium);
    }
}
