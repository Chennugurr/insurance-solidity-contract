// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseInsuranceTest} from "../BaseInsuranceTest.sol";
import {Types} from "../../src/libraries/Types.sol";
import {
    InvalidCoverageAmount,
    InvalidDuration,
    InvalidFeeRate,
    InvalidPremiumRate,
    ZeroAddress
} from "../../src/libraries/Errors.sol";

contract ProductRegistryTest is BaseInsuranceTest {
    function testProductManagerCanCreateProduct() public view {
        Types.Product memory product = registry.getProduct(productId);
        assertEq(product.id, productId);
        assertTrue(product.active);
        assertEq(product.oracle, address(oracle));
    }

    function testUnauthorizedCannotCreateProduct() public {
        Types.ProductConfig memory config = defaultProductConfig(address(oracle));
        vm.prank(attacker);
        vm.expectRevert();
        registry.createProduct(config);
    }

    function testCreateProductRejectsZeroOracle() public {
        Types.ProductConfig memory config = defaultProductConfig(address(0));
        vm.prank(productManager);
        vm.expectRevert(ZeroAddress.selector);
        registry.createProduct(config);
    }

    function testCreateProductRejectsInvalidCoverageBounds() public {
        Types.ProductConfig memory config = defaultProductConfig(address(oracle));
        config.minCoverageAmount = 100 * USDT;
        config.maxCoverageAmount = 10 * USDT;
        vm.prank(productManager);
        vm.expectRevert(InvalidCoverageAmount.selector);
        registry.createProduct(config);
    }

    function testCreateProductRejectsInvalidPremiumAndFeeRates() public {
        Types.ProductConfig memory config = defaultProductConfig(address(oracle));
        config.premiumRateBps = 5_001;
        vm.prank(productManager);
        vm.expectRevert(InvalidPremiumRate.selector);
        registry.createProduct(config);

        config = defaultProductConfig(address(oracle));
        config.protocolFeeRateBps = 2_001;
        vm.prank(productManager);
        vm.expectRevert(InvalidFeeRate.selector);
        registry.createProduct(config);
    }

    function testCreateProductRejectsInvalidDuration() public {
        Types.ProductConfig memory config = defaultProductConfig(address(oracle));
        config.minDuration = 0;
        vm.prank(productManager);
        vm.expectRevert(InvalidDuration.selector);
        registry.createProduct(config);
    }

    function testDeactivateProductBlocksNewPurchase() public {
        vm.prank(productManager);
        registry.deactivateProduct(productId);

        vm.prank(user);
        vm.expectRevert();
        core.buyPolicy(
            productId,
            COVERAGE_AMOUNT,
            uint48(block.timestamp + 1 hours),
            uint48(block.timestamp + 2 days),
            EXTERNAL_REF
        );
    }
}
