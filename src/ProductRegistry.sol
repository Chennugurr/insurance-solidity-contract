// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IProductRegistry} from "./interfaces/IProductRegistry.sol";
import {Types} from "./libraries/Types.sol";
import {
    InvalidCoverageAmount,
    InvalidDuration,
    InvalidFeeRate,
    InvalidPricingModel,
    InvalidPremiumTier,
    InvalidPremiumRate,
    InvalidProduct,
    ZeroAddress
} from "./libraries/Errors.sol";

/// @title ProductRegistry
/// @notice Stores immutable-by-design product configurations for future policy purchases.
contract ProductRegistry is AccessControl, IProductRegistry {
    bytes32 public constant ADMIN_ROLE = DEFAULT_ADMIN_ROLE;
    bytes32 public constant PRODUCT_MANAGER_ROLE = keccak256("PRODUCT_MANAGER_ROLE");

    uint256 public constant BPS_DENOMINATOR = 10_000;
    uint256 public constant MAX_PREMIUM_RATE_BPS = 5_000;
    uint256 public constant MAX_PROTOCOL_FEE_RATE_BPS = 2_000;
    uint48 public constant MAX_POLICY_DURATION = 365 days;
    uint48 public constant MAX_CLAIM_WINDOW = 30 days;
    uint48 public constant MAX_ORACLE_STALENESS_TOLERANCE = 7 days;
    uint256 public constant MAX_PREMIUM_TIERS = 8;

    uint256 public nextProductId = 1;

    mapping(uint256 productId => Types.Product product) private _products;
    mapping(uint256 productId => Types.PremiumTier[] tiers) private _premiumTiers;

    event ProductCreated(uint256 indexed productId, bytes32 indexed name, address indexed oracle);
    event ProductUpdated(uint256 indexed productId);
    event ProductStatusChanged(uint256 indexed productId, bool active);

    /// @notice Initializes the registry and grants admin/product-manager roles.
    /// @param admin Address receiving registry admin and product-manager permissions.
    constructor(address admin) {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(ADMIN_ROLE, admin);
        _grantRole(PRODUCT_MANAGER_ROLE, admin);
    }

    /// @notice Creates a new insurance product for future policy purchases.
    /// @param config Product configuration.
    /// @return productId Newly allocated product ID.
    function createProduct(Types.ProductConfig calldata config)
        external
        override
        onlyRole(PRODUCT_MANAGER_ROLE)
        returns (uint256 productId)
    {
        _validateCommonProductConfig(config);
        if (config.pricingModel != Types.PricingModel.FlatRate) revert InvalidPricingModel();
        if (config.premiumRateBps == 0 || config.premiumRateBps > MAX_PREMIUM_RATE_BPS) {
            revert InvalidPremiumRate();
        }

        productId = _storeProduct(config);
    }

    /// @notice Creates a new duration-tiered insurance product for future policy purchases.
    /// @param config Product configuration. `premiumRateBps` must be zero for tiered products.
    /// @param tiers Duration tiers sorted by ascending max duration.
    /// @return productId Newly allocated product ID.
    function createTieredProduct(Types.ProductConfig calldata config, Types.PremiumTier[] calldata tiers)
        external
        override
        onlyRole(PRODUCT_MANAGER_ROLE)
        returns (uint256 productId)
    {
        _validateCommonProductConfig(config);
        _validateTieredProductConfig(config, tiers);

        productId = _storeProduct(config);
        for (uint256 i = 0; i < tiers.length; ++i) {
            _premiumTiers[productId].push(tiers[i]);
        }
    }

    function _storeProduct(Types.ProductConfig calldata config) internal returns (uint256 productId) {
        productId = nextProductId++;
        _products[productId] = Types.Product({
            id: productId,
            active: true,
            name: config.name,
            oracle: config.oracle,
            riskSource: config.riskSource,
            minCoverageAmount: config.minCoverageAmount,
            maxCoverageAmount: config.maxCoverageAmount,
            premiumRateBps: config.premiumRateBps,
            protocolFeeRateBps: config.protocolFeeRateBps,
            minDuration: config.minDuration,
            maxDuration: config.maxDuration,
            claimWindow: config.claimWindow,
            oracleStalenessTolerance: config.oracleStalenessTolerance,
            maxActiveExposure: config.maxActiveExposure,
            triggerDirection: config.triggerDirection,
            pricingModel: config.pricingModel,
            triggerValue: config.triggerValue
        });

        emit ProductCreated(productId, config.name, config.oracle);
    }

    /// @notice Activates or deactivates a product for future purchases.
    /// @param productId Product identifier.
    /// @param active Whether the product should accept new purchases.
    function setProductStatus(uint256 productId, bool active) external override onlyRole(PRODUCT_MANAGER_ROLE) {
        if (!productExists(productId)) revert InvalidProduct();
        _products[productId].active = active;
        emit ProductStatusChanged(productId, active);
    }

    /// @notice Convenience function to deactivate a product.
    /// @param productId Product identifier.
    function deactivateProduct(uint256 productId) external onlyRole(PRODUCT_MANAGER_ROLE) {
        if (!productExists(productId)) revert InvalidProduct();
        _products[productId].active = false;
        emit ProductStatusChanged(productId, false);
    }

    /// @notice Returns a product. Nonexistent IDs return a zero-value product.
    /// @param productId Product identifier.
    /// @return product Product data.
    function getProduct(uint256 productId) external view override returns (Types.Product memory product) {
        product = _products[productId];
    }

    /// @notice Returns the duration premium tiers for a product.
    /// @param productId Product identifier.
    /// @return tiers Duration tiers sorted by ascending max duration.
    function getPremiumTiers(uint256 productId) external view override returns (Types.PremiumTier[] memory tiers) {
        tiers = _premiumTiers[productId];
    }

    /// @notice Returns whether a product exists.
    /// @param productId Product identifier.
    /// @return exists True if the product exists.
    function productExists(uint256 productId) public view override returns (bool exists) {
        exists = _products[productId].id != 0;
    }

    function _validateCommonProductConfig(Types.ProductConfig calldata config) internal pure {
        if (config.oracle == address(0)) revert ZeroAddress();
        if (config.name == bytes32(0)) revert InvalidProduct();
        if (config.minCoverageAmount == 0) revert InvalidCoverageAmount();
        if (config.maxCoverageAmount < config.minCoverageAmount) revert InvalidCoverageAmount();
        if (config.maxActiveExposure < config.minCoverageAmount) revert InvalidCoverageAmount();
        if (config.protocolFeeRateBps > MAX_PROTOCOL_FEE_RATE_BPS) revert InvalidFeeRate();
        if (config.minDuration == 0) revert InvalidDuration();
        if (config.maxDuration < config.minDuration || config.maxDuration > MAX_POLICY_DURATION) {
            revert InvalidDuration();
        }
        if (config.claimWindow == 0 || config.claimWindow > MAX_CLAIM_WINDOW) revert InvalidDuration();
        if (config.oracleStalenessTolerance == 0 || config.oracleStalenessTolerance > MAX_ORACLE_STALENESS_TOLERANCE) {
            revert InvalidDuration();
        }
    }

    function _validateTieredProductConfig(Types.ProductConfig calldata config, Types.PremiumTier[] calldata tiers)
        internal
        pure
    {
        if (config.pricingModel != Types.PricingModel.DurationTiered) revert InvalidPricingModel();
        if (config.premiumRateBps != 0) revert InvalidPremiumRate();
        if (tiers.length == 0 || tiers.length > MAX_PREMIUM_TIERS) revert InvalidPremiumTier();
        if (tiers[0].maxDuration < config.minDuration) revert InvalidPremiumTier();

        uint48 previousMaxDuration = 0;
        for (uint256 i = 0; i < tiers.length; ++i) {
            Types.PremiumTier calldata tier = tiers[i];
            if (tier.maxDuration == 0 || tier.maxDuration <= previousMaxDuration) revert InvalidPremiumTier();
            if (tier.annualRateBps == 0 || tier.annualRateBps > MAX_PREMIUM_RATE_BPS) {
                revert InvalidPremiumTier();
            }
            previousMaxDuration = tier.maxDuration;
        }

        if (previousMaxDuration < config.maxDuration) revert InvalidPremiumTier();
    }
}
