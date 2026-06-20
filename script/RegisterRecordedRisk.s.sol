// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {KeeperRecordedChainlinkOracle} from "../src/oracles/KeeperRecordedChainlinkOracle.sol";
import {Types} from "../src/libraries/Types.sol";

contract RegisterRecordedRisk is Script {
    function run() external {
        InsuranceCore core = InsuranceCore(vm.envAddress("INSURANCE_CORE"));
        uint256 productId = vm.envOr("PRODUCT_ID", uint256(1));
        Types.Product memory product = core.getProduct(productId);
        require(product.id != 0, "product not found");
        require(product.riskSource != address(0), "product riskSource must be feed");

        uint48 startTime = uint48(vm.envOr("START_TIME", block.timestamp + 1 hours));
        uint48 endTime = uint48(vm.envOr("END_TIME", block.timestamp + 2 days));
        bytes32 externalRefHash = keccak256(bytes(vm.envOr("EXTERNAL_REF", string("script-demo"))));
        uint48 stalenessTolerance = uint48(vm.envOr("ORACLE_STALENESS", uint256(product.oracleStalenessTolerance)));

        bytes32 riskId = core.computeRiskId(
            productId,
            product.oracle,
            product.riskSource,
            product.triggerDirection,
            product.triggerValue,
            startTime,
            endTime,
            externalRefHash
        );

        vm.startBroadcast();
        KeeperRecordedChainlinkOracle(product.oracle)
            .registerRisk(
                riskId,
                product.riskSource,
                product.triggerDirection,
                product.triggerValue,
                startTime,
                endTime,
                stalenessTolerance
            );
        vm.stopBroadcast();

        console2.log("Recorded risk registered");
        console2.logBytes32(riskId);
        console2.log("Product", productId);
        console2.log("Feed", product.riskSource);
        console2.log("Start", startTime);
        console2.log("End", endTime);
    }
}
