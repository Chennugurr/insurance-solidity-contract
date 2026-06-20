// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ManualResultOracle} from "../src/oracles/ManualResultOracle.sol";
import {Types} from "../src/libraries/Types.sol";
import {MockUSDT} from "../test/mocks/MockUSDT.sol";

contract RunLocalScenario is Script {
    function run() external {
        vm.startBroadcast();

        address actor = msg.sender;
        MockUSDT usdt = new MockUSDT();
        ManualResultOracle oracle = new ManualResultOracle(actor);
        ProductRegistry registry = new ProductRegistry(actor);
        InsurancePool pool = new InsurancePool(address(usdt), actor);
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), actor);
        pool.grantRole(pool.CORE_ROLE(), address(core));

        usdt.mint(actor, 20_000e6);
        usdt.approve(address(pool), type(uint256).max);
        pool.fundReserve(10_000e6);

        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("LOCAL-SCENARIO"),
                oracle: address(oracle),
                riskSource: address(0),
                minCoverageAmount: 10e6,
                maxCoverageAmount: 1_000e6,
                premiumRateBps: 500,
                protocolFeeRateBps: 1_000,
                minDuration: 1 days,
                maxDuration: 30 days,
                claimWindow: 7 days,
                oracleStalenessTolerance: 1 days,
                maxActiveExposure: 5_000e6,
                triggerDirection: Types.TriggerDirection.BelowOrEqual,
                pricingModel: Types.PricingModel.FlatRate,
                triggerValue: 99_000_000
            })
        );

        uint48 startTime = uint48(block.timestamp);
        uint48 endTime = startTime + 2 days;
        uint256 policyId = core.buyPolicy(productId, 100e6, startTime, endTime, keccak256("local-scenario"));
        Types.Policy memory policy = core.getPolicy(policyId);
        oracle.submitResult(policy.riskId, true, startTime + 1, keccak256("local-source"), 98_000_000, true);
        core.claim(policyId);

        vm.stopBroadcast();

        console2.log("MockUSDT", address(usdt));
        console2.log("InsuranceCore", address(core));
        console2.log("InsurancePool", address(pool));
        console2.log("Product ID", productId);
        console2.log("Policy ID", policyId);
        console2.log("Actor balance", usdt.balanceOf(actor));
        console2.log("Pool balance", usdt.balanceOf(address(pool)));
    }
}
