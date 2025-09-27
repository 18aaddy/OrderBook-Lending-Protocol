// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/MarketFactory.sol";
import "../src/mocks/MockPriceOracle.sol";

/**
 * @title DeploySepolia
 * @notice Deployment script for Sepolia testnet
 * @dev Deploys MarketFactory using existing Sepolia testnet tokens
 */
contract DeploySepolia is Script {
    // Sepolia testnet token addresses
    address constant SEPOLIA_USDC = 0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8; // USDC on Sepolia
    address constant SEPOLIA_WETH = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14; // WETH on Sepolia

    // Alternative tokens if above don't work
    address constant SEPOLIA_LINK = 0x779877A7B0D9E8603169DdbD7836e478b4624789; // LINK on Sepolia
    address constant SEPOLIA_DAI = 0x3e622317f8C93f7328350cF0B56d9eD4C620C5d6; // DAI on Sepolia (if available)

    // Deployment addresses
    MarketFactory public marketFactory;
    MockPriceOracle public priceOracle;

    // Configuration
    uint256 constant BASE_LTV = 7500; // 75% LTV

    // Realistic prices (18 decimals)
    uint256 constant USDC_PRICE = 1e18; // $1.00
    uint256 constant WETH_PRICE = 2000e18; // $2000.00
    uint256 constant LINK_PRICE = 15e18; // $15.00
    uint256 constant DAI_PRICE = 1e18; // $1.00

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("Deploying to Sepolia testnet...");
        console.log("Deployer address:", deployer);
        console.log("Deployer balance:", deployer.balance / 1e18, "ETH");

        require(
            deployer.balance > 0.1 ether,
            "Insufficient ETH balance for deployment"
        );

        vm.startBroadcast(deployerPrivateKey);

        // Deploy mock price oracle (since we don't have Chainlink on testnet setup)
        priceOracle = new MockPriceOracle();

        // Set prices for testnet tokens
        address[] memory assets = new address[](4);
        uint256[] memory prices = new uint256[](4);

        assets[0] = SEPOLIA_USDC;
        assets[1] = SEPOLIA_WETH;
        assets[2] = SEPOLIA_LINK;
        assets[3] = SEPOLIA_DAI;

        prices[0] = USDC_PRICE;
        prices[1] = WETH_PRICE;
        prices[2] = LINK_PRICE;
        prices[3] = DAI_PRICE;

        priceOracle.setPrices(assets, prices);

        // Deploy MarketFactory
        marketFactory = new MarketFactory();

        // Create primary market: USDC (collateral) / WETH (borrow)
        bytes32 usdcWethMarket = marketFactory.createMarket(
            SEPOLIA_USDC, // collateral
            SEPOLIA_WETH, // borrow asset
            address(priceOracle),
            BASE_LTV
        );

        // Create secondary market: LINK (collateral) / WETH (borrow)
        bytes32 linkWethMarket = marketFactory.createMarket(
            SEPOLIA_LINK, // collateral
            SEPOLIA_WETH, // borrow asset
            address(priceOracle),
            8000 // 80% LTV for LINK
        );

        vm.stopBroadcast();

        // Log deployment information
        console.log("\n=== SEPOLIA DEPLOYMENT SUCCESSFUL ===");
        console.log("MarketFactory:", address(marketFactory));
        console.log("Price Oracle:", address(priceOracle));

        console.log("\n=== TOKEN ADDRESSES ===");
        console.log("USDC (Sepolia):", SEPOLIA_USDC);
        console.log("WETH (Sepolia):", SEPOLIA_WETH);
        console.log("LINK (Sepolia):", SEPOLIA_LINK);
        console.log("DAI (Sepolia):", SEPOLIA_DAI);

        // Get and display market information
        MarketFactory.Market memory usdcMarket = marketFactory.getMarket(
            SEPOLIA_USDC,
            SEPOLIA_WETH
        );
        MarketFactory.Market memory linkMarket = marketFactory.getMarket(
            SEPOLIA_LINK,
            SEPOLIA_WETH
        );

        console.log("\n=== USDC/WETH MARKET ===");
        console.log("Market Key:", vm.toString(usdcWethMarket));
        console.log("Pool Address:", usdcMarket.pool);
        console.log("OrderBook Address:", usdcMarket.orderBook);
        console.log("Base LTV:", usdcMarket.baseLTV);

        console.log("\n=== LINK/WETH MARKET ===");
        console.log("Market Key:", vm.toString(linkWethMarket));
        console.log("Pool Address:", linkMarket.pool);
        console.log("OrderBook Address:", linkMarket.orderBook);
        console.log("Base LTV:", linkMarket.baseLTV);

        console.log("\n=== TOKEN PRICES ===");
        console.log("USDC Price: $", USDC_PRICE / 1e18);
        console.log("WETH Price: $", WETH_PRICE / 1e18);
        console.log("LINK Price: $", LINK_PRICE / 1e18);
        console.log("DAI Price: $", DAI_PRICE / 1e18);

        console.log("\n=== NEXT STEPS ===");
        console.log("1. Get testnet tokens from Sepolia faucets:");
        console.log("   - ETH: https://sepoliafaucet.com/");
        console.log("   - USDC: Use Aave faucet or Uniswap");
        console.log("   - WETH: Wrap ETH on Uniswap");
        console.log("2. Approve tokens for Pool and OrderBook contracts");
        console.log("3. Test the lending protocol on Sepolia");

        console.log("\n=== VERIFICATION ===");
        console.log("Verify contracts on Etherscan:");
        console.log(
            "forge verify-contract --chain sepolia",
            address(marketFactory),
            "src/MarketFactory.sol:MarketFactory"
        );
        console.log(
            "forge verify-contract --chain sepolia",
            address(priceOracle),
            "src/mocks/MockPriceOracle.sol:MockPriceOracle"
        );
    }
}
