// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {ManualResultOracle} from "../../src/oracles/ManualResultOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {MockUSDT} from "../mocks/MockUSDT.sol";
import {InsuranceHandler} from "./InsuranceHandler.sol";

contract InsuranceInvariantTest is Test {
    uint256 internal constant USDT = 1e6;

    MockUSDT internal token;
    ManualResultOracle internal oracle;
    ProductRegistry internal registry;
    InsurancePool internal pool;
    InsuranceCore internal core;
    InsuranceHandler internal handler;
    uint256 internal productId;

    function setUp() public {
        vm.warp(1_700_000_000);

        token = new MockUSDT();
        oracle = new ManualResultOracle(address(this));
        registry = new ProductRegistry(address(this));
        pool = new InsurancePool(address(token), address(this));
        core = new InsuranceCore(address(registry), address(pool), address(this));

        pool.grantRole(pool.CORE_ROLE(), address(core));

        productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("INVARIANT"),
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

        handler = new InsuranceHandler(token, oracle, registry, pool, core, productId);
        pool.grantRole(pool.INSURER_ROLE(), address(handler));
        pool.grantRole(pool.TREASURY_ROLE(), address(handler));
        oracle.grantRole(oracle.ORACLE_ROLE(), address(handler));

        token.mint(address(handler), 20_000 * USDT);
        handler.fundReserve(uint96(10_000 * USDT));

        targetContract(address(handler));
    }

    function invariant_TotalLockedCoverageIsBackedByClaimReserve() public view {
        assertLe(pool.totalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function invariant_ActiveExposureEqualsSumOfActivePolicies() public view {
        uint256 sum;
        uint256 count = handler.policyCount();
        for (uint256 i; i < count; ++i) {
            Types.Policy memory policy = core.getPolicy(handler.policyIdAt(i));
            if (policy.status == Types.PolicyStatus.Active || policy.status == Types.PolicyStatus.ClaimSubmitted) {
                sum += policy.coverageAmount;
            }
        }

        assertEq(pool.totalLockedCoverage(), sum);
        assertEq(pool.activeExposureByProduct(productId), sum);
    }

    function invariant_PolicyTermsHashNeverChanges() public view {
        uint256 count = handler.policyCount();
        for (uint256 i; i < count; ++i) {
            uint256 policyId = handler.policyIdAt(i);
            assertEq(core.getPolicy(policyId).termsHash, handler.termsHashAtPurchase(policyId));
        }
    }

    function invariant_TerminalPoliciesAreNotLocked() public view {
        uint256 count = handler.policyCount();
        for (uint256 i; i < count; ++i) {
            Types.Policy memory policy = core.getPolicy(handler.policyIdAt(i));
            if (
                policy.status == Types.PolicyStatus.Paid || policy.status == Types.PolicyStatus.Denied
                    || policy.status == Types.PolicyStatus.Expired || policy.status == Types.PolicyStatus.Cancelled
            ) {
                assertGt(policy.settledAt, 0);
            }
        }
    }
}
