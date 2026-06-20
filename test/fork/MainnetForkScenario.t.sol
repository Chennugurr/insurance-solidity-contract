// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {ChainlinkPriceFeedOracle} from "../../src/oracles/ChainlinkPriceFeedOracle.sol";
import {IAggregatorV3} from "../../src/interfaces/IAggregatorV3.sol";
import {Types} from "../../src/libraries/Types.sol";

contract MainnetForkScenarioTest is Test {
    address internal constant ETHEREUM_MAINNET_USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address internal constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function testFullForkScenarioWithRealUSDTAndChainlink() public {
        (string memory rpc, bool ok) = _mainnetRpc();
        if (!ok) return;

        vm.createSelectFork(rpc);

        address insurer = address(0xF00D);
        address buyer = address(0xBEEF);

        (, int256 answer,, uint256 updatedAt,) = IAggregatorV3(ETH_USD_FEED).latestRoundData();
        vm.warp(updatedAt - 1);

        ChainlinkPriceFeedOracle adapter = new ChainlinkPriceFeedOracle(address(this));
        ProductRegistry registry = new ProductRegistry(address(this));
        InsurancePool pool = new InsurancePool(ETHEREUM_MAINNET_USDT, address(this));
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), address(this));
        pool.grantRole(pool.CORE_ROLE(), address(core));
        pool.grantRole(pool.INSURER_ROLE(), insurer);

        deal(ETHEREUM_MAINNET_USDT, insurer, 10_000e6);
        deal(ETHEREUM_MAINNET_USDT, buyer, 1_000e6);

        vm.prank(insurer);
        IERC20(ETHEREUM_MAINNET_USDT).approve(address(pool), type(uint256).max);
        vm.prank(buyer);
        IERC20(ETHEREUM_MAINNET_USDT).approve(address(pool), type(uint256).max);

        vm.prank(insurer);
        pool.fundReserve(10_000e6);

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

        vm.prank(buyer);
        uint256 policyId = core.buyPolicy(
            productId,
            100e6,
            uint48(updatedAt - 1),
            uint48(updatedAt + 1 days),
            keccak256(abi.encode("mainnet-fork", ETH_USD_FEED))
        );

        Types.Policy memory policy = core.getPolicy(policyId);
        adapter.registerRisk(policy.riskId, ETH_USD_FEED, Types.TriggerDirection.BelowOrEqual, answer + 1, 2 days);

        vm.warp(updatedAt + 1);
        vm.prank(buyer);
        core.claim(policyId);

        assertEq(uint256(core.getPolicyStatus(policyId)), uint256(Types.PolicyStatus.Paid));
        assertLe(pool.getTotalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function _mainnetRpc() internal view returns (string memory rpc, bool ok) {
        try vm.envString("MAINNET_RPC_URL") returns (string memory value) {
            return (value, bytes(value).length != 0);
        } catch {
            return ("", false);
        }
    }
}
