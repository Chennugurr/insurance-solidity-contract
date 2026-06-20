// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {ManualResultOracle} from "../../src/oracles/ManualResultOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {MaliciousToken} from "../mocks/MaliciousToken.sol";

contract SecurityNegativeTest is Test {
    uint256 internal constant USDT = 1e6;

    function testMaliciousPaymentTokenCannotDoubleClaimViaCallback() public {
        vm.warp(1_700_000_000);

        MaliciousToken token = new MaliciousToken();
        ManualResultOracle oracle = new ManualResultOracle(address(this));
        ProductRegistry registry = new ProductRegistry(address(this));
        InsurancePool pool = new InsurancePool(address(token), address(this));
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), address(this));
        ReenteringPolicyholder holder = new ReenteringPolicyholder(core);

        pool.grantRole(pool.CORE_ROLE(), address(core));
        pool.grantRole(pool.INSURER_ROLE(), address(this));

        token.mint(address(this), 10_000 * USDT);
        token.mint(address(holder), 1_000 * USDT);
        token.approve(address(pool), type(uint256).max);
        holder.approve(address(token), address(pool));
        pool.fundReserve(10_000 * USDT);

        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("MALICIOUS-TOKEN"),
                oracle: address(oracle),
                riskSource: address(0),
                minCoverageAmount: 10 * USDT,
                maxCoverageAmount: 1_000 * USDT,
                premiumRateBps: 500,
                protocolFeeRateBps: 1_000,
                minDuration: 1 days,
                maxDuration: 30 days,
                claimWindow: 7 days,
                oracleStalenessTolerance: 1 days,
                maxActiveExposure: 5_000 * USDT,
                triggerDirection: Types.TriggerDirection.BelowOrEqual,
                pricingModel: Types.PricingModel.FlatRate,
                triggerValue: 99_000_000
            })
        );

        uint256 policyId =
            holder.buy(productId, 100 * USDT, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 2 days));
        Types.Policy memory policy = core.getPolicy(policyId);
        oracle.submitResult(policy.riskId, true, policy.startTime + 1, keccak256("trigger"), 1, true);
        vm.warp(policy.startTime + 2);

        token.setCallback(address(holder), abi.encodeCall(ReenteringPolicyholder.reenter, ()), true);
        holder.claimPolicy();

        assertTrue(holder.reenterAttempted());
        assertFalse(holder.reenterSucceeded());
        assertEq(token.balanceOf(address(holder)), 1_095 * USDT);
        assertEq(pool.getTotalLockedCoverage(), 0);
    }
}

contract ReenteringPolicyholder {
    InsuranceCore public immutable core;
    uint256 public policyId;
    bool public reenterAttempted;
    bool public reenterSucceeded;

    constructor(InsuranceCore core_) {
        core = core_;
    }

    function approve(address token, address spender) external {
        IERC20(token).approve(spender, type(uint256).max);
    }

    function buy(uint256 productId, uint256 coverage, uint48 startTime, uint48 endTime) external returns (uint256) {
        policyId = core.buyPolicy(productId, coverage, startTime, endTime, keccak256("reenter-ref"));
        return policyId;
    }

    function claimPolicy() external {
        core.claim(policyId);
    }

    function reenter() external {
        reenterAttempted = true;
        try core.claim(policyId) {
            reenterSucceeded = true;
        } catch {}
    }
}
