// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";
import {InvalidPremiumRate, InvalidPremiumTier, InvalidPricingModel} from "../../src/libraries/Errors.sol";

contract TieredPricingTest is BaseInsuranceTest {
    function testFlatRateProductStillUsesLegacyPremiumMath() public view {
        (uint256 grossPremium, uint256 protocolFee) = core.calculatePremium(productId, COVERAGE_AMOUNT, 30 days);

        assertEq(grossPremium, 5 * USDT);
        assertEq(protocolFee, 500_000);
        assertEq(registry.getPremiumTiers(productId).length, 0);
    }

    function testTieredProductCalculatesAnnualizedProrataPremium() public {
        uint256 tieredProductId = _createTieredProduct();

        (uint256 sevenDayPremium, uint256 sevenDayFee) = core.calculatePremium(tieredProductId, COVERAGE_AMOUNT, 7 days);
        uint256 expectedSevenDayPremium = Math.mulDiv(
            COVERAGE_AMOUNT, uint256(1_000) * uint256(7 days), uint256(365 days) * 10_000, Math.Rounding.Ceil
        );
        assertEq(sevenDayPremium, expectedSevenDayPremium);
        assertEq(sevenDayFee, sevenDayPremium * 1_000 / 10_000);

        (uint256 longerPremium,) = core.calculatePremium(tieredProductId, COVERAGE_AMOUNT, uint48(7 days + 1));
        uint256 expectedLongerPremium = Math.mulDiv(
            COVERAGE_AMOUNT, uint256(2_000) * uint256(7 days + 1), uint256(365 days) * 10_000, Math.Rounding.Ceil
        );
        assertEq(longerPremium, expectedLongerPremium);
    }

    function testTieredProductPurchaseStoresRoundedPremiumAndKeepsAccountingSolvent() public {
        uint256 tieredProductId = _createTinyTieredProduct();
        uint48 startTime = uint48(block.timestamp + 1 hours);
        uint48 endTime = startTime + 1 days;

        vm.prank(user);
        uint256 policyId = core.buyPolicy(tieredProductId, 1, startTime, endTime, keccak256("tiny-tiered"));

        Types.Policy memory policy = core.getPolicy(policyId);
        assertEq(policy.premium, 1);
        assertEq(policy.protocolFee, 0);
        assertLe(pool.getTotalLockedCoverage(), pool.getClaimReserveBalance());
    }

    function testTieredProductValidationRejectsBadTiers() public {
        Types.ProductConfig memory config = _tieredConfig();
        Types.PremiumTier[] memory tiers = new Types.PremiumTier[](0);

        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);

        tiers = new Types.PremiumTier[](2);
        tiers[0] = Types.PremiumTier({maxDuration: 30 days, annualRateBps: 1_000});
        tiers[1] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 2_000});
        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);

        tiers[0] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 0});
        tiers[1] = Types.PremiumTier({maxDuration: 30 days, annualRateBps: 2_000});
        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);

        tiers[0] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 5_001});
        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);

        config.premiumRateBps = 1;
        tiers[0] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 1_000});
        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumRate.selector);
        registry.createTieredProduct(config, tiers);
    }

    function testTieredProductValidationRejectsInsufficientDurationCoverage() public {
        Types.ProductConfig memory config = _tieredConfig();
        config.minDuration = 7 days;

        Types.PremiumTier[] memory tiers = new Types.PremiumTier[](2);
        tiers[0] = Types.PremiumTier({maxDuration: 1 days, annualRateBps: 1_000});
        tiers[1] = Types.PremiumTier({maxDuration: 30 days, annualRateBps: 2_000});

        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);

        config = _tieredConfig();
        tiers[0] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 1_000});
        tiers[1] = Types.PremiumTier({maxDuration: 29 days, annualRateBps: 2_000});

        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumTier.selector);
        registry.createTieredProduct(config, tiers);
    }

    function testFlatCreateProductRejectsTieredPricingModel() public {
        Types.ProductConfig memory config = _tieredConfig();
        config.premiumRateBps = 500;

        vm.prank(productManager);
        vm.expectRevert(InvalidPricingModel.selector);
        registry.createProduct(config);
    }

    function testGetPremiumTiersReturnsConfiguredTiers() public {
        uint256 tieredProductId = _createTieredProduct();
        Types.PremiumTier[] memory tiers = registry.getPremiumTiers(tieredProductId);

        assertEq(tiers.length, 2);
        assertEq(tiers[0].maxDuration, 7 days);
        assertEq(tiers[0].annualRateBps, 1_000);
        assertEq(tiers[1].maxDuration, 30 days);
        assertEq(tiers[1].annualRateBps, 2_000);
    }

    function _createTieredProduct() internal returns (uint256) {
        Types.PremiumTier[] memory tiers = new Types.PremiumTier[](2);
        tiers[0] = Types.PremiumTier({maxDuration: 7 days, annualRateBps: 1_000});
        tiers[1] = Types.PremiumTier({maxDuration: 30 days, annualRateBps: 2_000});

        vm.prank(productManager);
        return registry.createTieredProduct(_tieredConfig(), tiers);
    }

    function _createTinyTieredProduct() internal returns (uint256) {
        Types.ProductConfig memory config = _tieredConfig();
        config.minCoverageAmount = 1;
        config.maxCoverageAmount = 100 * USDT;
        config.maxActiveExposure = 1_000 * USDT;

        Types.PremiumTier[] memory tiers = new Types.PremiumTier[](1);
        tiers[0] = Types.PremiumTier({maxDuration: 30 days, annualRateBps: 1});

        vm.prank(productManager);
        return registry.createTieredProduct(config, tiers);
    }

    function _tieredConfig() internal view returns (Types.ProductConfig memory) {
        return Types.ProductConfig({
            name: bytes32("TIERED-DEPEG"),
            oracle: address(oracle),
            riskSource: address(0),
            minCoverageAmount: 10 * USDT,
            maxCoverageAmount: 1_000 * USDT,
            premiumRateBps: 0,
            protocolFeeRateBps: 1_000,
            minDuration: 1 days,
            maxDuration: 30 days,
            claimWindow: 7 days,
            oracleStalenessTolerance: 1 days,
            maxActiveExposure: 5_000 * USDT,
            triggerDirection: Types.TriggerDirection.BelowOrEqual,
            pricingModel: Types.PricingModel.DurationTiered,
            triggerValue: 99_000_000
        });
    }
}
