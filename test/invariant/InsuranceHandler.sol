// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {ManualResultOracle} from "../../src/oracles/ManualResultOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {MockUSDT} from "../mocks/MockUSDT.sol";

contract InsuranceHandler is Test {
    uint256 internal constant USDT = 1e6;
    uint256 internal constant MAX_POLICIES = 40;

    MockUSDT public immutable token;
    ManualResultOracle public immutable oracle;
    ProductRegistry public immutable registry;
    InsurancePool public immutable pool;
    InsuranceCore public immutable core;
    uint256 public immutable productId;

    uint256[] internal _policyIds;
    mapping(uint256 policyId => bytes32 termsHash) public termsHashAtPurchase;

    constructor(
        MockUSDT token_,
        ManualResultOracle oracle_,
        ProductRegistry registry_,
        InsurancePool pool_,
        InsuranceCore core_,
        uint256 productId_
    ) {
        token = token_;
        oracle = oracle_;
        registry = registry_;
        pool = pool_;
        core = core_;
        productId = productId_;

        token.approve(address(pool), type(uint256).max);
    }

    function fundReserve(uint96 amountRaw) public {
        uint256 amount = bound(uint256(amountRaw), 1 * USDT, 1_000 * USDT);
        token.mint(address(this), amount);
        try pool.fundReserve(amount) {} catch {}
    }

    function buyPolicy(uint96 coverageRaw, uint32 delayRaw, uint32 durationRaw, bytes32 ref) public {
        if (_policyIds.length >= MAX_POLICIES) return;

        uint256 coverage = bound(uint256(coverageRaw), 10 * USDT, 250 * USDT);
        uint48 delay = uint48(bound(uint256(delayRaw), 1 minutes, 2 days));
        uint48 duration = uint48(bound(uint256(durationRaw), 1 days, 30 days));
        uint48 startTime = uint48(block.timestamp) + delay;
        uint48 endTime = startTime + duration;

        token.mint(address(this), 20 * USDT);
        try core.buyPolicy(productId, coverage, startTime, endTime, ref) returns (uint256 policyId) {
            _policyIds.push(policyId);
            termsHashAtPurchase[policyId] = core.getPolicy(policyId).termsHash;
        } catch {}
    }

    function submitAndClaim(uint256 indexRaw, bool triggered) public {
        if (_policyIds.length == 0) return;
        uint256 policyId = _policyIds[indexRaw % _policyIds.length];
        Types.Policy memory policy = core.getPolicy(policyId);
        if (policy.status != Types.PolicyStatus.Active && policy.status != Types.PolicyStatus.ClaimSubmitted) return;

        Types.Product memory product = registry.getProduct(policy.productId);
        uint256 closeTime = uint256(policy.endTime) + product.claimWindow;
        if (block.timestamp > closeTime) return;
        if (block.timestamp < policy.startTime) vm.warp(policy.startTime + 1);

        try oracle.submitResult(
            policy.riskId,
            triggered,
            policy.startTime + 1,
            keccak256(abi.encode("invariant-result", policyId, triggered)),
            triggered ? int256(98_000_000) : int256(101_000_000),
            true
        ) {}
            catch {}

        try core.claim(policyId) {} catch {}
    }

    function cancelPolicy(uint256 indexRaw) public {
        if (_policyIds.length == 0) return;
        uint256 policyId = _policyIds[indexRaw % _policyIds.length];
        Types.Policy memory policy = core.getPolicy(policyId);
        if (policy.status != Types.PolicyStatus.Active || block.timestamp >= policy.startTime) return;
        try core.cancelPolicy(policyId) {} catch {}
    }

    function expirePolicy(uint256 indexRaw) public {
        if (_policyIds.length == 0) return;
        uint256 policyId = _policyIds[indexRaw % _policyIds.length];
        Types.Policy memory policy = core.getPolicy(policyId);
        if (policy.status != Types.PolicyStatus.Active) return;
        Types.Product memory product = registry.getProduct(policy.productId);
        vm.warp(uint256(policy.endTime) + product.claimWindow + 1);
        try core.expirePolicy(policyId) {} catch {}
    }

    function withdrawFees(uint96 amountRaw) public {
        uint256 fees = pool.accruedProtocolFees();
        if (fees == 0) return;
        uint256 amount = bound(uint256(amountRaw), 1, fees);
        try pool.withdrawProtocolFees(address(this), amount) {} catch {}
    }

    function withdrawExcessReserve(uint96 amountRaw) public {
        uint256 available = pool.getAvailableReserve();
        if (available == 0) return;
        uint256 amount = bound(uint256(amountRaw), 1, available);
        try pool.withdrawExcessReserve(address(this), amount) {} catch {}
    }

    function policyCount() external view returns (uint256) {
        return _policyIds.length;
    }

    function policyIdAt(uint256 index) external view returns (uint256) {
        return _policyIds[index];
    }
}
