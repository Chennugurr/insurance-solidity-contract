// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ManualResultOracle} from "../src/oracles/ManualResultOracle.sol";

contract SubmitOracleResult is Script {
    function run() external {
        ManualResultOracle oracle = ManualResultOracle(vm.envAddress("MANUAL_ORACLE"));
        bytes32 riskId = vm.envBytes32("RISK_ID");
        bool triggered = vm.envOr("TRIGGERED", uint256(1)) == 1;
        uint48 observedAt = uint48(vm.envOr("OBSERVED_AT", block.timestamp));
        bytes32 dataHash = keccak256(bytes(vm.envOr("DATA_REF", string("manual-result"))));
        int256 observedValue = int256(vm.envOr("OBSERVED_VALUE", uint256(98_000_000)));
        bool finalized = vm.envOr("FINALIZED", uint256(1)) == 1;

        vm.startBroadcast();
        oracle.submitResult(riskId, triggered, observedAt, dataHash, observedValue, finalized);
        vm.stopBroadcast();

        console2.logBytes32(riskId);
        console2.log("Oracle result submitted");
    }
}
