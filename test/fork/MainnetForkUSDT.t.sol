// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract MainnetForkUSDTTest is Test {
    using SafeERC20 for IERC20;

    address internal constant ETHEREUM_MAINNET_USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;

    function testMainnetUSDTDecimalsAreSix() public {
        (string memory rpc, bool ok) = _mainnetRpc();
        if (!ok) return;

        vm.createSelectFork(rpc);
        assertEq(IERC20Metadata(ETHEREUM_MAINNET_USDT).decimals(), 6);
    }

    function testMainnetUSDTDealAndTransferOnFork() public {
        (string memory rpc, bool ok) = _mainnetRpc();
        if (!ok) return;

        vm.createSelectFork(rpc);
        address alice = address(0xA11CE);
        address bob = address(0xB0B);
        deal(ETHEREUM_MAINNET_USDT, alice, 1_000e6);

        vm.prank(alice);
        IERC20(ETHEREUM_MAINNET_USDT).safeTransfer(bob, 100e6);

        assertEq(IERC20(ETHEREUM_MAINNET_USDT).balanceOf(bob), 100e6);
    }

    function _mainnetRpc() internal view returns (string memory rpc, bool ok) {
        try vm.envString("MAINNET_RPC_URL") returns (string memory value) {
            return (value, bytes(value).length != 0);
        } catch {
            return ("", false);
        }
    }
}
