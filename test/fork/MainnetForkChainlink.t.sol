// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ChainlinkPriceFeedOracle} from "../../src/oracles/ChainlinkPriceFeedOracle.sol";
import {IAggregatorV3} from "../../src/interfaces/IAggregatorV3.sol";
import {Types} from "../../src/libraries/Types.sol";

contract MainnetForkChainlinkTest is Test {
    address internal constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function testMainnetChainlinkFeedAdapterReadsLatestPrice() public {
        (string memory rpc, bool ok) = _mainnetRpc();
        if (!ok) return;

        vm.createSelectFork(rpc);
        ChainlinkPriceFeedOracle adapter = new ChainlinkPriceFeedOracle(address(this));
        (, int256 answer,, uint256 updatedAt,) = IAggregatorV3(ETH_USD_FEED).latestRoundData();
        vm.warp(updatedAt + 1);

        bytes32 belowRisk = keccak256("fork-eth-below");
        adapter.registerRisk(belowRisk, ETH_USD_FEED, Types.TriggerDirection.BelowOrEqual, answer + 1, 2 days);
        assertTrue(adapter.getRiskResult(belowRisk).triggered);
        assertEq(adapter.getRiskResult(belowRisk).observedValue, answer);
        assertEq(adapter.getFeedDecimals(ETH_USD_FEED), 8);

        bytes32 aboveRisk = keccak256("fork-eth-above");
        adapter.registerRisk(aboveRisk, ETH_USD_FEED, Types.TriggerDirection.AboveOrEqual, answer - 1, 2 days);
        assertTrue(adapter.getRiskResult(aboveRisk).triggered);
    }

    function _mainnetRpc() internal view returns (string memory rpc, bool ok) {
        try vm.envString("MAINNET_RPC_URL") returns (string memory value) {
            return (value, bytes(value).length != 0);
        } catch {
            return ("", false);
        }
    }
}
