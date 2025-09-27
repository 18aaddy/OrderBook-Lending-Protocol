// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/MarketFactory.sol";
import "../src/mocks/MockERC20.sol";
import "../src/mocks/MockPriceOracle.sol";

contract MarketFactoryTest is Test {
    MarketFactory public marketFactory;
    MockERC20 public usdc;
    MockERC20 public weth;
    MockPriceOracle public priceOracle;
    
    address public owner;
    address public user1;
    
    uint256 constant BASE_LTV = 7500; // 75%
    uint256 constant USDC_PRICE = 1e18; // $1.00
    uint256 constant WETH_PRICE = 2000e18; // $2000.00

    function setUp() public {
        owner = address(this);
        user1 = makeAddr("user1");
        
        // Deploy contracts
        marketFactory = new MarketFactory();
        usdc = new MockERC20("USD Coin", "USDC", 6, 1_000_000e6);
        weth = new MockERC20("Wrapped Ether", "WETH", 18, 1_000_000e18);
        priceOracle = new MockPriceOracle();
        
        // Set prices
        priceOracle.setPrice(address(usdc), USDC_PRICE);
        priceOracle.setPrice(address(weth), WETH_PRICE);
    }

    function test_InitialState() public {
        assertEq(marketFactory.owner(), owner);
        assertEq(marketFactory.getMarketCount(), 0);
    }

    function test_CreateMarket() public {
        bytes32 marketKey = marketFactory.createMarket(
            address(usdc),
            address(weth),
            address(priceOracle),
            BASE_LTV
        );
        
        // Check market was created
        MarketFactory.Market memory market = marketFactory.getMarket(address(usdc), address(weth));
        assertEq(market.collateral, address(usdc));
        assertEq(market.borrow, address(weth));
        assertEq(market.oracle, address(priceOracle));
        assertEq(market.baseLTV, BASE_LTV);
        assertNotEq(market.pool, address(0));
        assertNotEq(market.orderBook, address(0));
        
        // Check market count increased
        assertEq(marketFactory.getMarketCount(), 1);
        
        // Check market exists
        assertTrue(marketFactory.marketExists(address(usdc), address(weth)));
    }

    // function test_CreateMarket_EmitsEvent() public {
    //     vm.expectEmit(true, true, false, true);
    //     emit MarketFactory.MarketCreated(
    //         address(usdc),
    //         address(weth),
    //         address(0), // pool address will be different
    //         address(0), // orderBook address will be different
    //         address(priceOracle),
    //         BASE_LTV
    //     );
        
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_GetAllMarkets() public {
    //     // Create first market
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
        
    //     // Create second market (reverse pair)
    //     marketFactory.createMarket(
    //         address(weth),
    //         address(usdc),
    //         address(priceOracle),
    //         8000 // 80% LTV
    //     );
        
    //     MarketFactory.Market[] memory markets = marketFactory.getAllMarkets();
    //     assertEq(markets.length, 2);
    //     assertEq(markets[0].collateral, address(usdc));
    //     assertEq(markets[1].collateral, address(weth));
    // }

    // function test_GetMarketByIndex() public {
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
        
    //     MarketFactory.Market memory market = marketFactory.getMarketByIndex(0);
    //     assertEq(market.collateral, address(usdc));
    //     assertEq(market.borrow, address(weth));
    // }

    // function test_TransferOwnership() public {
    //     marketFactory.transferOwnership(user1);
    //     assertEq(marketFactory.owner(), user1);
    // }

    // // Error condition tests
    // function test_CreateMarket_RevertIf_NotOwner() public {
    //     vm.prank(user1);
    //     vm.expectRevert("MarketFactory: caller is not the owner");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_CreateMarket_RevertIf_InvalidCollateral() public {
    //     vm.expectRevert("MarketFactory: invalid collateral address");
    //     marketFactory.createMarket(
    //         address(0),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_CreateMarket_RevertIf_InvalidBorrow() public {
    //     vm.expectRevert("MarketFactory: invalid borrow address");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(0),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_CreateMarket_RevertIf_InvalidOracle() public {
    //     vm.expectRevert("MarketFactory: invalid oracle address");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(0),
    //         BASE_LTV
    //     );
    // }

    // function test_CreateMarket_RevertIf_SameAssets() public {
    //     vm.expectRevert("MarketFactory: collateral and borrow must be different");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(usdc),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_CreateMarket_RevertIf_InvalidLTV() public {
    //     vm.expectRevert("MarketFactory: invalid baseLTV");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         0 // Invalid LTV
    //     );
        
    //     vm.expectRevert("MarketFactory: invalid baseLTV");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         10001 // Invalid LTV > 100%
    //     );
    // }

    // function test_CreateMarket_RevertIf_MarketExists() public {
    //     // Create market first time
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
        
    //     // Try to create same market again
    //     vm.expectRevert("MarketFactory: market already exists");
    //     marketFactory.createMarket(
    //         address(usdc),
    //         address(weth),
    //         address(priceOracle),
    //         BASE_LTV
    //     );
    // }

    // function test_GetMarket_RevertIf_MarketDoesNotExist() public {
    //     vm.expectRevert("MarketFactory: market does not exist");
    //     marketFactory.getMarket(address(usdc), address(weth));
    // }

    // function test_GetMarketByIndex_RevertIf_IndexOutOfBounds() public {
    //     vm.expectRevert("MarketFactory: index out of bounds");
    //     marketFactory.getMarketByIndex(0);
    // }

    // function test_TransferOwnership_RevertIf_NotOwner() public {
    //     vm.prank(user1);
    //     vm.expectRevert("MarketFactory: caller is not the owner");
    //     marketFactory.transferOwnership(user1);
    // }

    // function test_TransferOwnership_RevertIf_ZeroAddress() public {
    //     vm.expectRevert("MarketFactory: new owner is the zero address");
    //     marketFactory.transferOwnership(address(0));
    // }
}
