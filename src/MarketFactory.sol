// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Pool} from "./Pool.sol";
import {OrderBook} from "./OrderBook.sol";

/**
 * @title MarketFactory
 * @notice Factory contract for deploying new lending markets (Pool + OrderBook pairs)
 * @dev This is an MVP implementation of the MarketFactory as described in ARCHITECTURE.md
 */
contract MarketFactory {
    /// @notice Market configuration struct
    struct Market {
        address collateral; // Collateral asset (e.g., USDC)
        address borrow; // Borrow asset (e.g., WETH)
        address pool; // Pool contract address
        address orderBook; // OrderBook contract address
        address oracle; // Price oracle address
        uint256 baseLTV; // Base loan-to-value ratio (in basis points, e.g., 7500 = 75%)
    }

    /// @notice Mapping from market key to Market struct
    mapping(bytes32 => Market) public markets;

    /// @notice Array of all market keys for enumeration
    bytes32[] public allMarketKeys;

    /// @notice Owner of the factory (for access control)
    address public owner;

    /// @notice Events
    event MarketCreated(
        address indexed collateral,
        address indexed borrow,
        address pool,
        address orderBook,
        address oracle,
        uint256 baseLTV
    );

    event OwnershipTransferred(
        address indexed previousOwner,
        address indexed newOwner
    );

    /// @notice Modifier to restrict access to owner
    modifier onlyOwner() {
        require(msg.sender == owner, "MarketFactory: caller is not the owner");
        _;
    }

    /// @notice Constructor
    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    /**
     * @notice Creates a new lending market
     * @param collateral Address of the collateral asset
     * @param borrow Address of the borrow asset
     * @param oracle Address of the price oracle
     * @param baseLTV Base loan-to-value ratio in basis points (e.g., 7500 = 75%)
     * @return marketKey The unique identifier for the created market
     */
    function createMarket(
        address collateral,
        address borrow,
        address oracle,
        uint256 baseLTV
    ) external onlyOwner returns (bytes32 marketKey) {
        require(
            collateral != address(0),
            "MarketFactory: invalid collateral address"
        );
        require(borrow != address(0), "MarketFactory: invalid borrow address");
        require(oracle != address(0), "MarketFactory: invalid oracle address");
        require(
            collateral != borrow,
            "MarketFactory: collateral and borrow must be different"
        );
        require(
            baseLTV > 0 && baseLTV <= 10000,
            "MarketFactory: invalid baseLTV"
        );

        // Generate market key
        marketKey = keccak256(abi.encodePacked(collateral, borrow));

        // Check if market already exists
        require(
            markets[marketKey].pool == address(0),
            "MarketFactory: market already exists"
        );

        // Deploy Pool contract
        Pool pool = new Pool(borrow, collateral);

        // Deploy OrderBook contract
        OrderBook orderBook = new OrderBook(
            collateral,
            borrow,
            oracle,
            baseLTV
        );

        // Set the orderBook address in the pool
        pool.setOrderBook(address(orderBook));

        // Store market information
        markets[marketKey] = Market({
            collateral: collateral,
            borrow: borrow,
            pool: address(pool),
            orderBook: address(orderBook),
            oracle: oracle,
            baseLTV: baseLTV
        });

        // Add to enumeration array
        allMarketKeys.push(marketKey);

        emit MarketCreated(
            collateral,
            borrow,
            address(pool),
            address(orderBook),
            oracle,
            baseLTV
        );
    }

    /**
     * @notice Gets market information for a given collateral/borrow pair
     * @param collateral Address of the collateral asset
     * @param borrow Address of the borrow asset
     * @return market The Market struct containing all market information
     */
    function getMarket(
        address collateral,
        address borrow
    ) external view returns (Market memory market) {
        bytes32 marketKey = keccak256(abi.encodePacked(collateral, borrow));
        market = markets[marketKey];
        require(
            market.pool != address(0),
            "MarketFactory: market does not exist"
        );
    }

    /**
     * @notice Gets all active markets
     * @return allMarkets Array of all Market structs
     */
    function getAllMarkets()
        external
        view
        returns (Market[] memory allMarkets)
    {
        uint256 length = allMarketKeys.length;
        allMarkets = new Market[](length);

        for (uint256 i = 0; i < length; i++) {
            allMarkets[i] = markets[allMarketKeys[i]];
        }
    }

    /**
     * @notice Gets the total number of markets
     * @return count The number of active markets
     */
    function getMarketCount() external view returns (uint256 count) {
        return allMarketKeys.length;
    }

    /**
     * @notice Gets market by index
     * @param index The index of the market
     * @return market The Market struct at the given index
     */
    function getMarketByIndex(
        uint256 index
    ) external view returns (Market memory market) {
        require(
            index < allMarketKeys.length,
            "MarketFactory: index out of bounds"
        );
        return markets[allMarketKeys[index]];
    }

    /**
     * @notice Transfers ownership of the factory
     * @param newOwner Address of the new owner
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(
            newOwner != address(0),
            "MarketFactory: new owner is the zero address"
        );
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /**
     * @notice Checks if a market exists for the given collateral/borrow pair
     * @param collateral Address of the collateral asset
     * @param borrow Address of the borrow asset
     * @return exists True if the market exists, false otherwise
     */
    function marketExists(
        address collateral,
        address borrow
    ) external view returns (bool exists) {
        bytes32 marketKey = keccak256(abi.encodePacked(collateral, borrow));
        return markets[marketKey].pool != address(0);
    }
}
