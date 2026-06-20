// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {InsuranceCore} from "../src/InsuranceCore.sol";
import {InsurancePool} from "../src/InsurancePool.sol";
import {ProductRegistry} from "../src/ProductRegistry.sol";
import {ChainlinkPriceFeedOracle} from "../src/oracles/ChainlinkPriceFeedOracle.sol";
import {IAggregatorV3} from "../src/interfaces/IAggregatorV3.sol";
import {Types} from "../src/libraries/Types.sol";

contract RunForkScenario is Script {
    address internal constant ETHEREUM_MAINNET_USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address internal constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function run() external {
        vm.startBroadcast();

        address actor = msg.sender;
        ChainlinkPriceFeedOracle adapter = new ChainlinkPriceFeedOracle(actor);
        ProductRegistry registry = new ProductRegistry(actor);
        InsurancePool pool = new InsurancePool(ETHEREUM_MAINNET_USDT, actor);
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), actor);
        pool.grantRole(pool.CORE_ROLE(), address(core));

        IERC20(ETHEREUM_MAINNET_USDT).approve(address(pool), type(uint256).max);
        (, int256 answer,, uint256 updatedAt,) = IAggregatorV3(ETH_USD_FEED).latestRoundData();

        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("FORK-SCENARIO"),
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

        console2.log("Deploy complete on fork/local RPC");
        console2.log("Core", address(core));
        console2.log("Pool", address(pool));
        console2.log("Adapter", address(adapter));
        console2.log("Product ID", productId);
        console2.log("Latest feed timestamp", updatedAt);
    }
}
