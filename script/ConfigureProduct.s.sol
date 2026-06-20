// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {Types} from "../src/libraries/Types.sol";

contract ConfigureProduct is Script {
    function run() external {
        ProductRegistry registry = ProductRegistry(vm.envAddress("PRODUCT_REGISTRY"));
        address oracle = vm.envAddress("PRODUCT_ORACLE");
        address riskSource = vm.envOr("RISK_SOURCE", address(0));

        vm.startBroadcast();
        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("CONFIGURED"),
                oracle: oracle,
                riskSource: riskSource,
                minCoverageAmount: vm.envOr("MIN_COVERAGE", uint256(10e6)),
                maxCoverageAmount: vm.envOr("MAX_COVERAGE", uint256(1_000e6)),
                premiumRateBps: vm.envOr("PREMIUM_RATE_BPS", uint256(500)),
                protocolFeeRateBps: vm.envOr("PROTOCOL_FEE_RATE_BPS", uint256(1_000)),
                minDuration: uint48(vm.envOr("MIN_DURATION", uint256(1 days))),
                maxDuration: uint48(vm.envOr("MAX_DURATION", uint256(30 days))),
                claimWindow: uint48(vm.envOr("CLAIM_WINDOW", uint256(7 days))),
                oracleStalenessTolerance: uint48(vm.envOr("ORACLE_STALENESS", uint256(1 days))),
                maxActiveExposure: vm.envOr("MAX_ACTIVE_EXPOSURE", uint256(5_000e6)),
                triggerDirection: Types.TriggerDirection.BelowOrEqual,
                pricingModel: Types.PricingModel.FlatRate,
                triggerValue: int256(vm.envOr("TRIGGER_VALUE", uint256(99_000_000)))
            })
        );
        vm.stopBroadcast();

        console2.log("Configured productId", productId);
    }
}
