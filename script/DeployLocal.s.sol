// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/MarketFactory.sol";
import "../src/mocks/MockERC20.sol";
import "../src/mocks/MockPriceOracle.sol";

/**
 * @title DeployLocal
 * @notice Deployment script for local Anvil chain
 * @dev Deploys MarketFactory with mock tokens and oracle for testing
 */
contract DeployLocal is Script {
    // Deployment addresses will be logged
    MarketFactory public marketFactory;
    MockERC20 public usdc;
    MockERC20 public weth;
    MockPriceOracle public priceOracle;

    // Configuration
    uint8 constant USDC_DECIMALS = 6;
    uint8 constant WETH_DECIMALS = 18;
    uint256 constant INITIAL_SUPPLY = 1_000_000; // 1M tokens
    uint256 constant BASE_LTV = 7500; // 75% LTV

    // Mock prices (18 decimals)
    uint256 constant USDC_PRICE = 1e18; // $1.00
    uint256 constant WETH_PRICE = 2000e18; // $2000.00

    function run() external {
        address deployer = makeAddr("deployer");

        console.log("Deploying to local Anvil chain...");
        console.log("Deployer address:", deployer);

        vm.startBroadcast(deployer);

        // Deploy mock tokens
        usdc = new MockERC20(
            "USD Coin",
            "USDC",
            USDC_DECIMALS,
            INITIAL_SUPPLY * 10 ** USDC_DECIMALS
        );

        weth = new MockERC20(
            "Wrapped Ether",
            "WETH",
            WETH_DECIMALS,
            INITIAL_SUPPLY * 10 ** WETH_DECIMALS
        );

        // Deploy mock price oracle
        priceOracle = new MockPriceOracle();

        // Set initial prices
        address[] memory assets = new address[](2);
        uint256[] memory prices = new uint256[](2);

        assets[0] = address(usdc);
        assets[1] = address(weth);
        prices[0] = USDC_PRICE;
        prices[1] = WETH_PRICE;

        priceOracle.setPrices(assets, prices);

        // Deploy MarketFactory
        marketFactory = new MarketFactory();

        // Create a market for USDC/WETH
        bytes32 marketKey = marketFactory.createMarket(
            address(usdc), // collateral
            address(weth), // borrow asset
            address(priceOracle),
            BASE_LTV
        );

        vm.stopBroadcast();

        // Log deployment addresses
        console.log("\n=== DEPLOYMENT SUCCESSFUL ===");
        console.log("MarketFactory:", address(marketFactory));
        console.log("USDC Token:", address(usdc));
        console.log("WETH Token:", address(weth));
        console.log("Price Oracle:", address(priceOracle));

        // Get market info
        MarketFactory.Market memory market = marketFactory.getMarket(
            address(usdc),
            address(weth)
        );
        console.log("\n=== MARKET CREATED ===");
        console.log("Market Key:", vm.toString(marketKey));
        console.log("Pool Address:", market.pool);
        console.log("OrderBook Address:", market.orderBook);
        console.log("Base LTV:", market.baseLTV);

        console.log("\n=== TOKEN PRICES ===");
        console.log("USDC Price: $", USDC_PRICE / 1e18);
        console.log("WETH Price: $", WETH_PRICE / 1e18);

        console.log("\n=== NEXT STEPS ===");
        console.log("1. Fund accounts with tokens using mint() function");
        console.log("2. Approve tokens for Pool and OrderBook contracts");
        console.log("3. Test lending by calling Pool.deposit()");
        console.log(
            "4. Test borrowing by calling OrderBook.depositAndBorrow()"
        );
    }
}
