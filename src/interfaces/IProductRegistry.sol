// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Types} from "../libraries/Types.sol";

/// @title IProductRegistry
/// @notice Product configuration registry for insurance products.
interface IProductRegistry {
    function createProduct(Types.ProductConfig calldata config) external returns (uint256 productId);

    function createTieredProduct(Types.ProductConfig calldata config, Types.PremiumTier[] calldata tiers)
        external
        returns (uint256 productId);

    function setProductStatus(uint256 productId, bool active) external;

    function getProduct(uint256 productId) external view returns (Types.Product memory product);

    function getPremiumTiers(uint256 productId) external view returns (Types.PremiumTier[] memory tiers);

    function productExists(uint256 productId) external view returns (bool);
}
