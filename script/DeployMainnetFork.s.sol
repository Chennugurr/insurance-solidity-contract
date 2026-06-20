// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ChainlinkPriceFeedOracle} from "../src/oracles/ChainlinkPriceFeedOracle.sol";
import {IAggregatorV3} from "../src/interfaces/IAggregatorV3.sol";
import {Types} from "../src/libraries/Types.sol";

contract DeployMainnetFork is Script {
    address internal constant ETHEREUM_MAINNET_USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address internal constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function run() external {
        vm.startBroadcast();

        address deployer = msg.sender;
        ChainlinkPriceFeedOracle adapter = new ChainlinkPriceFeedOracle(deployer);
        ProductRegistry registry = new ProductRegistry(deployer);
        InsurancePool pool = new InsurancePool(ETHEREUM_MAINNET_USDT, deployer);
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), deployer);
        pool.grantRole(pool.CORE_ROLE(), address(core));

        (, int256 answer,,,) = IAggregatorV3(ETH_USD_FEED).latestRoundData();
        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("FORK-ETH-USD"),
                oracle: address(adapter),
                riskSource: ETH_USD_FEED,
                minCoverageAmount: 10e6,
                maxCoverageAmount: 1_000e6,
                premiumRateBps: 500,
                protocolFeeRateBps: 1_000,
                minDuration: 1 days,
                maxDuration: 30 days,
                claimWindow: 7 days,
                oracleStalenessTolerance: 2 days,
                maxActiveExposure: 5_000e6,
                triggerDirection: Types.TriggerDirection.BelowOrEqual,
                pricingModel: Types.PricingModel.FlatRate,
                triggerValue: answer + 1
            })
        );

        vm.stopBroadcast();

        console2.log("ChainlinkPriceFeedOracle", address(adapter));
        console2.log("ProductRegistry", address(registry));
        console2.log("InsurancePool", address(pool));
        console2.log("InsuranceCore", address(core));
        console2.log("Fork productId", productId);
    }
}
