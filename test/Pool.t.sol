// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/Pool.sol";
import "../src/mocks/MockERC20.sol";

contract PoolTest is Test {
    Pool public pool;
    MockERC20 public borrowAsset; // WETH
    MockERC20 public collateralAsset; // USDC
    
    address public factory;
    address public orderBook;
    address public lender1;
    address public lender2;
    
    uint256 constant INITIAL_SUPPLY = 1_000_000e18;

    function setUp() public {
        factory = address(this);
        orderBook = makeAddr("orderBook");
        lender1 = makeAddr("lender1");
        lender2 = makeAddr("lender2");
        
        // Deploy tokens
        borrowAsset = new MockERC20("Wrapped Ether", "WETH", 18, INITIAL_SUPPLY);
        collateralAsset = new MockERC20("USD Coin", "USDC", 6, INITIAL_SUPPLY);
        
        // Deploy pool
        pool = new Pool(address(borrowAsset), address(collateralAsset));
        
        // Set orderBook
        pool.setOrderBook(orderBook);
        
        // Fund lenders
        borrowAsset.mint(lender1, 10000e18);
        borrowAsset.mint(lender2, 10000e18);
    }

    function test_InitialState() public {
        assertEq(pool.borrowAsset(), address(borrowAsset));
        assertEq(pool.collateralAsset(), address(collateralAsset));
        assertEq(pool.orderBook(), orderBook);
        assertEq(pool.factory(), factory);
        assertEq(pool.totalLiquidity(), 0);
        assertEq(pool.totalDebt(), 0);
        assertEq(pool.totalShares(), 0);
        assertEq(pool.baseRate(), 200); // 2%
        assertEq(pool.slope(), 1000); // 10%
    }

    function test_Deposit() public {
        uint256 depositAmount = 1000e18;
        
        vm.startPrank(lender1);
        borrowAsset.approve(address(pool), depositAmount);
        
        uint256 sharesMinted = pool.deposit(depositAmount);
        vm.stopPrank();
        
        // Check shares minted (first deposit should be 1:1)
        assertEq(sharesMinted, depositAmount);
        assertEq(pool.shares(lender1), depositAmount);
        assertEq(pool.totalShares(), depositAmount);
        assertEq(pool.totalLiquidity(), depositAmount);
        
        // Check token transfer
        assertEq(borrowAsset.balanceOf(address(pool)), depositAmount);
        assertEq(borrowAsset.balanceOf(lender1), 10000e18 - depositAmount);
    }

    function test_Deposit_MultipleUsers() public {
        uint256 deposit1 = 1000e18;
        uint256 deposit2 = 2000e18;
        
        // First deposit
        vm.startPrank(lender1);
        borrowAsset.approve(address(pool), deposit1);
        uint256 shares1 = pool.deposit(deposit1);
        vm.stopPrank();
        
        // Second deposit
        vm.startPrank(lender2);
        borrowAsset.approve(address(pool), deposit2);
        uint256 shares2 = pool.deposit(deposit2);
        vm.stopPrank();
        
        assertEq(shares1, deposit1); // First deposit 1:1
        assertEq(shares2, deposit2); // Second deposit also 1:1 (no interest yet)
        assertEq(pool.totalShares(), deposit1 + deposit2);
        assertEq(pool.totalLiquidity(), deposit1 + deposit2);
    }

    function test_Withdraw() public {
        uint256 depositAmount = 1000e18;
        uint256 withdrawShares = 500e18;
        
        // Deposit first
        vm.startPrank(lender1);
        borrowAsset.approve(address(pool), depositAmount);
        pool.deposit(depositAmount);
        
        // Withdraw
        uint256 amountOut = pool.withdraw(withdrawShares);
        vm.stopPrank();
        
        assertEq(amountOut, withdrawShares); // 1:1 ratio
        assertEq(pool.shares(lender1), depositAmount - withdrawShares);
        assertEq(pool.totalShares(), depositAmount - withdrawShares);
        assertEq(pool.totalLiquidity(), depositAmount - withdrawShares);
        assertEq(borrowAsset.balanceOf(lender1), 10000e18 - depositAmount + amountOut);
    }

    function test_UtilizationRate() public {
        uint256 depositAmount = 1000e18;
        uint256 borrowAmount = 300e18;
        
        // Deposit liquidity
        vm.startPrank(lender1);
        borrowAsset.approve(address(pool), depositAmount);
        pool.deposit(depositAmount);
        vm.stopPrank();
        
        // Simulate borrow
        vm.prank(orderBook);
        pool.onBorrow(borrowAmount);
        
        uint256 utilization = pool.utilizationRate();
        assertEq(utilization, (borrowAmount * 10000) / depositAmount); // 30% = 3000 basis points
    }

    // function test_GetCurrentBorrowRate() public {
    //     uint256 depositAmount = 1000e18;
    //     uint256 borrowAmount = 500e18; // 50% utilization
        
    //     // Deposit liquidity
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     // Simulate borrow to create utilization
    //     vm.prank(orderBook);
    //     pool.onBorrow(borrowAmount);
        
    //     uint256 borrowRate = pool.getCurrentBorrowRate();
    //     uint256 expectedRate = 200 + (1000 * 5000) / 10000; // baseRate + slope * utilization
    //     assertEq(borrowRate, expectedRate);
    // }

    // function test_OnBorrow() public {
    //     uint256 depositAmount = 1000e18;
    //     uint256 borrowAmount = 300e18;
        
    //     // Deposit liquidity first
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     // Simulate borrow from OrderBook
    //     vm.prank(orderBook);
    //     pool.onBorrow(borrowAmount);
        
    //     assertEq(pool.totalDebt(), borrowAmount);
    //     assertEq(borrowAsset.balanceOf(address(pool)), depositAmount - borrowAmount);
    //     assertEq(borrowAsset.balanceOf(orderBook), borrowAmount);
    // }

    // function test_OnRepay() public {
    //     uint256 depositAmount = 1000e18;
    //     uint256 borrowAmount = 300e18;
    //     uint256 repayAmount = 150e18;
        
    //     // Setup: deposit and borrow
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     vm.prank(orderBook);
    //     pool.onBorrow(borrowAmount);
        
    //     // Simulate repayment
    //     borrowAsset.mint(orderBook, repayAmount);
    //     vm.startPrank(orderBook);
    //     borrowAsset.approve(address(pool), repayAmount);
    //     pool.onRepay(repayAmount);
    //     vm.stopPrank();
        
    //     assertEq(pool.totalDebt(), borrowAmount - repayAmount);
    // }

    // function test_AccrueInterest() public {
    //     uint256 depositAmount = 1000e18;
    //     uint256 borrowAmount = 500e18;
        
    //     // Setup: deposit and borrow
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     vm.prank(orderBook);
    //     pool.onBorrow(borrowAmount);
        
    //     uint256 initialDebt = pool.totalDebt();
    //     uint256 initialLiquidity = pool.totalLiquidity();
        
    //     // Fast forward time by 1 year
    //     vm.warp(block.timestamp + 365 days);
        
    //     // Accrue interest
    //     pool.accrueInterest();
        
    //     // Check that debt and liquidity increased
    //     assertGt(pool.totalDebt(), initialDebt);
    //     assertGt(pool.totalLiquidity(), initialLiquidity);
    // }

    // function test_GetAvailableLiquidity() public {
    //     uint256 depositAmount = 1000e18;
    //     uint256 borrowAmount = 300e18;
        
    //     // Deposit liquidity
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     assertEq(pool.getAvailableLiquidity(), depositAmount);
        
    //     // Borrow some
    //     vm.prank(orderBook);
    //     pool.onBorrow(borrowAmount);
        
    //     assertEq(pool.getAvailableLiquidity(), depositAmount - borrowAmount);
    // }

    // function test_GetExchangeRate() public {
    //     uint256 depositAmount = 1000e18;
        
    //     // Initial rate should be 1:1
    //     assertEq(pool.getExchangeRate(), 1e18);
        
    //     // After deposit, still 1:1
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     assertEq(pool.getExchangeRate(), 1e18);
    // }

    // function test_GetLenderInfo() public {
    //     uint256 depositAmount = 1000e18;
        
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     (uint256 lenderShares, uint256 lenderBalance) = pool.getLenderInfo(lender1);
    //     assertEq(lenderShares, depositAmount);
    //     assertEq(lenderBalance, depositAmount);
    // }

    // // Error condition tests
    // function test_Deposit_RevertIf_ZeroAmount() public {
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: deposit amount must be greater than 0");
    //     pool.deposit(0);
    // }

    // function test_Withdraw_RevertIf_ZeroAmount() public {
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: withdraw amount must be greater than 0");
    //     pool.withdraw(0);
    // }

    // function test_Withdraw_RevertIf_InsufficientShares() public {
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: insufficient shares");
    //     pool.withdraw(100e18);
    // }

    // function test_Withdraw_RevertIf_InsufficientLiquidity() public {
    //     uint256 depositAmount = 1000e18;
        
    //     // Deposit
    //     vm.startPrank(lender1);
    //     borrowAsset.approve(address(pool), depositAmount);
    //     pool.deposit(depositAmount);
    //     vm.stopPrank();
        
    //     // Borrow all liquidity
    //     vm.prank(orderBook);
    //     pool.onBorrow(depositAmount);
        
    //     // Try to withdraw
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: insufficient liquidity");
    //     pool.withdraw(depositAmount);
    // }

    // function test_OnBorrow_RevertIf_NotOrderBook() public {
    //     vm.expectRevert("Pool: caller is not the orderBook");
    //     pool.onBorrow(100e18);
    // }

    // function test_OnBorrow_RevertIf_ZeroAmount() public {
    //     vm.prank(orderBook);
    //     vm.expectRevert("Pool: borrow amount must be greater than 0");
    //     pool.onBorrow(0);
    // }

    // function test_OnBorrow_RevertIf_InsufficientLiquidity() public {
    //     vm.prank(orderBook);
    //     vm.expectRevert("Pool: insufficient liquidity");
    //     pool.onBorrow(100e18);
    // }

    // function test_OnRepay_RevertIf_NotOrderBook() public {
    //     vm.expectRevert("Pool: caller is not the orderBook");
    //     pool.onRepay(100e18);
    // }

    // function test_OnRepay_RevertIf_ZeroAmount() public {
    //     vm.prank(orderBook);
    //     vm.expectRevert("Pool: repay amount must be greater than 0");
    //     pool.onRepay(0);
    // }

    // function test_SetOrderBook_RevertIf_NotFactory() public {
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: caller is not the factory");
    //     pool.setOrderBook(makeAddr("newOrderBook"));
    // }

    // function test_UpdateRateParameters_RevertIf_NotFactory() public {
    //     vm.prank(lender1);
    //     vm.expectRevert("Pool: caller is not the factory");
    //     pool.updateRateParameters(300, 1200);
    // }

    // function test_UpdateRateParameters() public {
    //     pool.updateRateParameters(300, 1200);
    //     assertEq(pool.baseRate(), 300);
    //     assertEq(pool.slope(), 1200);
    // }

    // function test_UpdateRateParameters_RevertIf_BaseRateTooHigh() public {
    //     vm.expectRevert("Pool: base rate too high");
    //     pool.updateRateParameters(5001, 1000); // > 50%
    // }

    // function test_UpdateRateParameters_RevertIf_SlopeTooHigh() public {
    //     vm.expectRevert("Pool: slope too high");
    //     pool.updateRateParameters(200, 10001); // > 100%
    // }
}
