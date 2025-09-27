// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/OrderBook.sol";
import "../src/Pool.sol";
import "../src/mocks/MockERC20.sol";
import "../src/mocks/MockPriceOracle.sol";

contract OrderBookTest is Test {
    OrderBook public orderBook;
    Pool public pool;
    MockERC20 public collateralAsset; // USDC
    MockERC20 public borrowAsset; // WETH
    MockPriceOracle public priceOracle;
    
    address public borrower1;
    address public borrower2;
    address public lender1;
    address public liquidator;
    
    uint256 constant MAX_LTV = 7500; // 75%
    uint256 constant USDC_PRICE = 1e18; // $1.00
    uint256 constant WETH_PRICE = 2000e18; // $2000.00
    uint256 constant INITIAL_SUPPLY = 1_000_000e18;

    function setUp() public {
        borrower1 = makeAddr("borrower1");
        borrower2 = makeAddr("borrower2");
        lender1 = makeAddr("lender1");
        liquidator = makeAddr("liquidator");
        
        // Deploy tokens
        collateralAsset = new MockERC20("USD Coin", "USDC", 6, INITIAL_SUPPLY);
        borrowAsset = new MockERC20("Wrapped Ether", "WETH", 18, INITIAL_SUPPLY);
        
        // Deploy price oracle
        priceOracle = new MockPriceOracle();
        priceOracle.setPrice(address(collateralAsset), USDC_PRICE);
        priceOracle.setPrice(address(borrowAsset), WETH_PRICE);
        
        // Deploy pool
        pool = new Pool(address(borrowAsset), address(collateralAsset));
        
        // Deploy orderbook
        orderBook = new OrderBook(
            address(collateralAsset),
            address(borrowAsset),
            address(priceOracle),
            MAX_LTV
        );
        
        // Link pool and orderbook
        pool.setOrderBook(address(orderBook));
        // orderBook.setPool(address(pool));
        
        // Fund accounts
        collateralAsset.mint(borrower1, 10000e6); // 10,000 USDC
        collateralAsset.mint(borrower2, 10000e6);
        borrowAsset.mint(lender1, 100e18); // 100 WETH
        borrowAsset.mint(liquidator, 50e18); // 50 WETH
        
        // Setup liquidity in pool
        vm.startPrank(lender1);
        borrowAsset.approve(address(pool), 50e18);
        pool.deposit(50e18);
        vm.stopPrank();
    }

    function test_InitialState() public {
        assertEq(orderBook.collateralAsset(), address(collateralAsset));
        assertEq(orderBook.borrowAsset(), address(borrowAsset));
        assertEq(orderBook.pool(), address(pool));
        assertEq(orderBook.priceOracle(), address(priceOracle));
        assertEq(orderBook.maxLTV(), MAX_LTV);
        assertEq(orderBook.loanIdCounter(), 0);
    }

    function test_DepositAndBorrow() public {
        uint256 collateralAmount = 2000e6; // $2000 USDC
        uint256 borrowAmount = 0.5e18; // 0.5 WETH ($1000)
        
        vm.startPrank(borrower1);
        collateralAsset.approve(address(orderBook), collateralAmount);
        
        uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
        vm.stopPrank();
        
        // Check loan was created
        (
            address borrower,
            uint256 collateral,
            uint256 debt,
            uint256 rate,
            uint256 lastAccrued,
            bool repaid
        ) = orderBook.loans(loanId);
        
        assertEq(borrower, borrower1);
        assertEq(collateral, collateralAmount);
        assertEq(debt, borrowAmount);
        assertGt(rate, 0);
        assertEq(lastAccrued, block.timestamp);
        assertFalse(repaid);
        
        // Check tokens were transferred
        assertEq(collateralAsset.balanceOf(address(orderBook)), collateralAmount);
        assertEq(borrowAsset.balanceOf(borrower1), borrowAmount);
        assertEq(orderBook.loanIdCounter(), 1);
    }

//     function test_Repay_PartialRepayment() public {
//         // Create loan first
//         uint256 collateralAmount = 2000e6;
//         uint256 borrowAmount = 0.5e18;
        
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), collateralAmount);
//         uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
        
//         // Partial repayment
//         uint256 repayAmount = 0.2e18;
//         borrowAsset.approve(address(orderBook), repayAmount);
//         orderBook.repay(loanId, repayAmount);
//         vm.stopPrank();
        
//         // Check loan debt reduced
//         (, , uint256 debt, , , bool repaid) = orderBook.loans(loanId);
//         assertEq(debt, borrowAmount - repayAmount);
//         assertFalse(repaid);
//     }

//     function test_Repay_FullRepayment() public {
//         // Create loan first
//         uint256 collateralAmount = 2000e6;
//         uint256 borrowAmount = 0.5e18;
        
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), collateralAmount);
//         uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
        
//         // Full repayment
//         borrowAsset.approve(address(orderBook), borrowAmount);
//         orderBook.repay(loanId, borrowAmount);
//         vm.stopPrank();
        
//         // Check loan is fully repaid
//         (, , uint256 debt, , , bool repaid) = orderBook.loans(loanId);
//         assertEq(debt, 0);
//         assertTrue(repaid);
//     }

    function test_WithdrawCollateral() public {
        // Create and repay loan first
        uint256 collateralAmount = 2000e6;
        uint256 borrowAmount = 0.5e18;
        
        vm.startPrank(borrower1);
        collateralAsset.approve(address(orderBook), collateralAmount);
        uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
        
        // Repay loan
        borrowAsset.approve(address(orderBook), borrowAmount);
        orderBook.repay(loanId, borrowAmount);
        
        // Withdraw collateral
        uint256 withdrawAmount = 1000e6;
        orderBook.withdrawCollateral(loanId, withdrawAmount);
        vm.stopPrank();
        
        // Check collateral reduced
        (, uint256 collateral, , , , ) = orderBook.loans(loanId);
        assertEq(collateral, collateralAmount - withdrawAmount);
        assertEq(collateralAsset.balanceOf(borrower1), 10000e6 - collateralAmount + withdrawAmount);
    }

//     function test_GetHealthFactor() public {
//         uint256 collateralAmount = 2000e6; // $2000
//         uint256 borrowAmount = 0.5e18; // $1000
        
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), collateralAmount);
//         uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
//         vm.stopPrank();
        
//         uint256 healthFactor = orderBook.getHealthFactor(loanId);
//         // Health factor = collateralValue / debtValue = $2000 / $1000 = 2.0
//         assertEq(healthFactor, 2e18);
//     }

//     function test_CurrentLTV() public {
//         uint256 collateralAmount = 2000e6; // $2000
//         uint256 borrowAmount = 0.5e18; // $1000
        
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), collateralAmount);
//         uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
//         vm.stopPrank();
        
//         uint256 ltv = orderBook.currentLTV(loanId);
//         // LTV = debtValue / collateralValue = $1000 / $2000 = 50% = 5000 basis points
//         assertEq(ltv, 5000);
//     }

    function test_Liquidate() public {
        uint256 collateralAmount = 1500e6; // $1500
        uint256 borrowAmount = 0.6e18; // $1200 (80% LTV, above 75% limit)
        
        // Create unhealthy loan by manipulating price
        vm.startPrank(borrower1);
        collateralAsset.approve(address(orderBook), collateralAmount);
        uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
        vm.stopPrank();
        
        // Manipulate price to make loan unhealthy
        priceOracle.setPrice(address(borrowAsset), 2500e18); // WETH price up to $2500
        
        // Check loan is unhealthy
        uint256 healthFactor = orderBook.getHealthFactor(loanId);
        assertLt(healthFactor, 1e18);
        
        // Liquidate
        vm.startPrank(liquidator);
        borrowAsset.approve(address(orderBook), borrowAmount);
        orderBook.liquidate(loanId);
        vm.stopPrank();
        
        // Check loan is liquidated
        (, uint256 collateral, uint256 debt, , , bool repaid) = orderBook.loans(loanId);
        assertEq(debt, 0);
        assertEq(collateral, 0);
        assertTrue(repaid);
        
        // Check liquidator received collateral
        assertEq(collateralAsset.balanceOf(liquidator), collateralAmount);
    }

//     function test_PreviewBorrowRate() public {
//         uint256 rate = orderBook.previewBorrowRate();
//         assertGt(rate, 0);
//     }

//     // Error condition tests
//     function test_DepositAndBorrow_RevertIf_ZeroCollateral() public {
//         vm.prank(borrower1);
//         vm.expectRevert(OrderBook.InvalidAmount.selector);
//         orderBook.depositAndBorrow(0, 1e18);
//     }

//     function test_DepositAndBorrow_RevertIf_ZeroBorrow() public {
//         vm.prank(borrower1);
//         vm.expectRevert(OrderBook.InvalidAmount.selector);
//         orderBook.depositAndBorrow(1000e6, 0);
//     }

//     function test_DepositAndBorrow_RevertIf_LTVTooHigh() public {
//         uint256 collateralAmount = 1000e6; // $1000
//         uint256 borrowAmount = 0.8e18; // $1600 (160% LTV, way above 75%)
        
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), collateralAmount);
//         vm.expectRevert(OrderBook.InvalidLTV.selector);
//         orderBook.depositAndBorrow(collateralAmount, borrowAmount);
//         vm.stopPrank();
//     }

//     function test_Repay_RevertIf_NotOwner() public {
//         // Create loan as borrower1
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         vm.stopPrank();
        
//         // Try to repay as borrower2
//         vm.prank(borrower2);
//         vm.expectRevert(OrderBook.NotOwner.selector);
//         orderBook.repay(loanId, 0.1e18);
//     }

//     function test_Repay_RevertIf_LoanAlreadyRepaid() public {
//         // Create and fully repay loan
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         borrowAsset.approve(address(orderBook), 0.5e18);
//         orderBook.repay(loanId, 0.5e18);
        
//         // Try to repay again
//         vm.expectRevert(OrderBook.LoanAlreadyRepaid.selector);
//         orderBook.repay(loanId, 0.1e18);
//         vm.stopPrank();
//     }

//     function test_Repay_RevertIf_ZeroAmount() public {
//         // Create loan
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
        
//         // Try to repay zero
//         vm.expectRevert(OrderBook.InsufficientRepayAmount.selector);
//         orderBook.repay(loanId, 0);
//         vm.stopPrank();
//     }

//     function test_WithdrawCollateral_RevertIf_NotOwner() public {
//         // Create and repay loan as borrower1
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         borrowAsset.approve(address(orderBook), 0.5e18);
//         orderBook.repay(loanId, 0.5e18);
//         vm.stopPrank();
        
//         // Try to withdraw as borrower2
//         vm.prank(borrower2);
//         vm.expectRevert(OrderBook.NotOwner.selector);
//         orderBook.withdrawCollateral(loanId, 1000e6);
//     }

//     function test_WithdrawCollateral_RevertIf_CollateralLocked() public {
//         // Create loan but don't repay
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
        
//         // Try to withdraw collateral
//         vm.expectRevert(OrderBook.CollateralLocked.selector);
//         orderBook.withdrawCollateral(loanId, 1000e6);
//         vm.stopPrank();
//     }

//     function test_WithdrawCollateral_RevertIf_InvalidAmount() public {
//         // Create and repay loan
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         borrowAsset.approve(address(orderBook), 0.5e18);
//         orderBook.repay(loanId, 0.5e18);
        
//         // Try to withdraw zero
//         vm.expectRevert(OrderBook.InvalidAmount.selector);
//         orderBook.withdrawCollateral(loanId, 0);
        
//         // Try to withdraw more than available
//         vm.expectRevert(OrderBook.InvalidAmount.selector);
//         orderBook.withdrawCollateral(loanId, 3000e6);
//         vm.stopPrank();
//     }

//     function test_Liquidate_RevertIf_LoanAlreadyRepaid() public {
//         // Create and repay loan
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         borrowAsset.approve(address(orderBook), 0.5e18);
//         orderBook.repay(loanId, 0.5e18);
//         vm.stopPrank();
        
//         // Try to liquidate
//         vm.prank(liquidator);
//         vm.expectRevert(OrderBook.LoanAlreadyRepaid.selector);
//         orderBook.liquidate(loanId);
//     }

//     function test_Liquidate_RevertIf_LoanHealthy() public {
//         // Create healthy loan
//         vm.startPrank(borrower1);
//         collateralAsset.approve(address(orderBook), 2000e6);
//         uint256 loanId = orderBook.depositAndBorrow(2000e6, 0.5e18);
//         vm.stopPrank();
        
//         // Try to liquidate healthy loan
//         vm.prank(liquidator);
//         vm.expectRevert(OrderBook.LoanNotHealthy.selector);
//         orderBook.liquidate(loanId);
//     }

//     function test_SetPool_RevertIf_PoolAlreadySet() public {
//         vm.expectRevert("OrderBook: pool already set");
//         orderBook.setPool(makeAddr("newPool"));
//     }

//     function test_SetPool_RevertIf_InvalidPool() public {
//         // Deploy new orderbook without pool set
//         OrderBook newOrderBook = new OrderBook(
//             address(collateralAsset),
//             address(borrowAsset),
//             address(priceOracle),
//             MAX_LTV
//         );
        
//         vm.expectRevert("OrderBook: invalid pool address");
//         newOrderBook.setPool(address(0));
//     }
}
