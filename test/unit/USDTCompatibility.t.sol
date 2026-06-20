// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {InsuranceCore} from "../../src/InsuranceCore.sol";
import {InsurancePool} from "../../src/InsurancePool.sol";
import {ProductRegistry} from "../../src/ProductRegistry.sol";
import {ManualResultOracle} from "../../src/oracles/ManualResultOracle.sol";
import {Types} from "../../src/libraries/Types.sol";
import {InvalidTokenDecimals} from "../../src/libraries/Errors.sol";
import {MockNonStandardUSDT} from "../mocks/MockNonStandardUSDT.sol";
import {MockUSDT} from "../mocks/MockUSDT.sol";

contract USDTCompatibilityTest is Test {
    uint256 internal constant USDT = 1e6;

    function testNonStandardNoReturnUSDTWorksForPremiumPayoutRefundAndFees() public {
        vm.warp(1_700_000_000);
        address insurer = address(0xA1);
        address buyer = address(0xB1);
        address treasury = address(0xC1);

        MockNonStandardUSDT token = new MockNonStandardUSDT();
        ManualResultOracle oracle = new ManualResultOracle(address(this));
        ProductRegistry registry = new ProductRegistry(address(this));
        InsurancePool pool = new InsurancePool(address(token), address(this));
        InsuranceCore core = new InsuranceCore(address(registry), address(pool), address(this));
        pool.grantRole(pool.CORE_ROLE(), address(core));
        pool.grantRole(pool.INSURER_ROLE(), insurer);
        pool.grantRole(pool.TREASURY_ROLE(), treasury);

        token.mint(insurer, 10_000 * USDT);
        token.mint(buyer, 1_000 * USDT);

        vm.prank(insurer);
        token.approve(address(pool), type(uint256).max);
        vm.prank(buyer);
        token.approve(address(pool), type(uint256).max);

        vm.prank(insurer);
        pool.fundReserve(10_000 * USDT);

        uint256 productId = registry.createProduct(
            Types.ProductConfig({
                name: bytes32("NO-RETURN-USDT"),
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

        vm.prank(buyer);
        uint256 policyId = core.buyPolicy(
            productId, 100 * USDT, uint48(block.timestamp + 1 hours), uint48(block.timestamp + 2 days), keccak256("ref")
        );

        Types.Policy memory policy = core.getPolicy(policyId);
        oracle.submitResult(policy.riskId, true, policy.startTime + 1, keccak256("data"), 1, true);

        vm.warp(policy.startTime + 2);
        vm.prank(buyer);
        core.claim(policyId);
        assertEq(token.balanceOf(buyer), 1_095 * USDT);

        vm.prank(buyer);
        uint48 secondStart = uint48(block.timestamp + 2 hours);
        uint48 secondEnd = secondStart + 2 days;
        uint256 policyId2 = core.buyPolicy(productId, 100 * USDT, secondStart, secondEnd, keccak256("ref2"));
        vm.prank(buyer);
        core.cancelPolicy(policyId2);

        uint256 fees = pool.accruedProtocolFees();
        vm.prank(treasury);
        pool.withdrawProtocolFees(treasury, fees);
        assertEq(token.balanceOf(treasury), fees);
    }

    function testRejectsNonSixDecimalToken() public {
        MockUSDT standard = new MockUSDT();
        standard.mint(address(this), 1);
        BadDecimalsToken bad = new BadDecimalsToken();
        vm.expectRevert(InvalidTokenDecimals.selector);
        new InsurancePool(address(bad), address(this));
    }
}

contract BadDecimalsToken {
    function decimals() external pure returns (uint8) {
        return 18;
    }
}
