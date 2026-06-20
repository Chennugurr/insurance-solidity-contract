// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ManualResultOracle} from "../src/oracles/ManualResultOracle.sol";
import {Types} from "../src/libraries/Types.sol";
import {MockUSDT} from "../test/mocks/MockUSDT.sol";

contract DeployLocal is Script {
    function run() external {
        vm.startBroadcast();

        address deployer = msg.sender;
        MockUSDT usdt = new MockUSDT();
        ManualResultOracle oracle = new ManualResultOracle(deployer);
        ProductRegistry registry = new ProductRegistry(deployer);
        InsurancePool pool = new InsurancePool(address(usdt), deployer);
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), deployer);

        pool.grantRole(pool.CORE_ROLE(), address(core));

        uint256 productId = registry.createProduct(_defaultProduct(address(oracle)));
        usdt.mint(deployer, 1_000_000e6);

        vm.stopBroadcast();

        console2.log("MockUSDT", address(usdt));
        console2.log("ManualResultOracle", address(oracle));
        console2.log("ProductRegistry", address(registry));
        console2.log("InsurancePool", address(pool));
        console2.log("InsuranceCore", address(core));
        console2.log("Default productId", productId);
    }

    function _defaultProduct(address oracle) internal pure returns (Types.ProductConfig memory) {
        return Types.ProductConfig({
            name: bytes32("LOCAL-DEPEG"),
            oracle: oracle,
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
        });
    }
}
