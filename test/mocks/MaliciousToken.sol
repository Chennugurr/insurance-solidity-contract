// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title MaliciousToken
/// @notice 6-decimal ERC-20 that can call a configured callback during transfers.
contract MaliciousToken is ERC20 {
    address public callbackTarget;
    bytes public callbackData;
    bool public callbackEnabled;
    bool private _inCallback;

    constructor() ERC20("Malicious USDT", "mUSDT") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setCallback(address target, bytes calldata data, bool enabled) external {
        callbackTarget = target;
        callbackData = data;
        callbackEnabled = enabled;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        bool ok = super.transfer(to, amount);
        _maybeCallback();
        return ok;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        bool ok = super.transferFrom(from, to, amount);
        _maybeCallback();
        return ok;
    }

    function _maybeCallback() internal {
        if (!callbackEnabled || callbackTarget == address(0) || _inCallback) return;
        _inCallback = true;
        (bool ok,) = callbackTarget.call(callbackData);
        ok;
        _inCallback = false;
    }
}
