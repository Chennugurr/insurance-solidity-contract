// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";

contract ClaimPolicy is Script {
    function run() external {
        InsuranceCore core = InsuranceCore(vm.envAddress("INSURANCE_CORE"));
        uint256 policyId = vm.envUint("POLICY_ID");

        vm.startBroadcast();
        core.claim(policyId);
        vm.stopBroadcast();

        console2.log("Claim submitted and settled", policyId);
    }
}
