// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.19;

// import "forge-std/Test.sol";
// import "../src/MarketFactory.sol";
// import "../src/Pool.sol";
// import "../src/OrderBook.sol";
// import "../src/mocks/MockERC20.sol";
// import "../src/mocks/MockPriceOracle.sol";

// /**
//  * @title Integration Test
//  * @notice Tests the complete lending protocol flow from market creation to liquidation
//  */
// contract IntegrationTest is Test {
//     MarketFactory public marketFactory;
//     Pool public pool;
//     OrderBook public orderBook;
//     MockERC20 public usdc;
//     MockERC20 public weth;
//     MockPriceOracle public priceOracle;
    
//     address public owner;
//     address public lender1;
//     address public lender2;
//     address public borrower1;
//     address public borrower2;
//     address public liquidator;
    
//     uint256 constant BASE_LTV = 7500; // 75%
//     uint256 constant USDC_PRICE = 1e18; // $1.00
//     uint256 constant WETH_PRICE = 2000e18; // $2000.00

//     function setUp() public {
//         owner = address(this);
//         lender1 = makeAddr("lender1");
//         lender2 = makeAddr("lender2");
//         borrower1 = makeAddr("borrower1");
//         borrower2 = makeAddr("borrower2");
//         liquidator = makeAddr("liquidator");
        
//         // Deploy all contracts
//         marketFactory = new MarketFactory();
//         usdc = new MockERC20("USD Coin", "USDC", 6, 1_000_000e6);
//         weth = new MockERC20("Wrapped Ether", "WETH", 18, 1_000_000e18);
//         priceOracle = new MockPriceOracle();
        
//         // Set prices
//         priceOracle.setPrice(address(usdc), USDC_PRICE);
//         priceOracle.setPrice(address(weth), WETH_PRICE);
        
//         // Create market
//         marketFactory.createMarket(
//             address(usdc),
//             address(weth),
//             address(priceOracle),
//             BASE_LTV
//         );
        
//         // Get market contracts
//         MarketFactory.Market memory market = marketFactory.getMarket(address(usdc), address(weth));
//         pool = Pool(market.pool);
//         orderBook = OrderBook(market.orderBook);
        
//         // Fund accounts
//         weth.mint(lender1, 50e18);
//         weth.mint(lender2, 30e18);
//         usdc.mint(borrower1, 10000e6);
//         usdc.mint(borrower2, 15000e6);
//         weth.mint(liquidator, 20e18);
//     }

//     function test_FullLendingFlow() public {
//         // Step 1: Lenders provide liquidity
//         vm.startPrank(lender1);
//         weth.approve(address(pool), 30e18);
//         uint256 shares1 = pool.deposit(30e18);
//         vm.stopPrank();
        
//         vm.startPrank(lender2);
//         weth.approve(address(pool), 20e18);
//         uint256 shares2 = pool.deposit(20e18);
//         vm.stopPrank();
        
//         // Verify pool state
//         assertEq(pool.totalLiquidity(), 50e18);
//         assertEq(pool.totalShares(), 50e18);
//         assertEq(pool.shares(lender1), shares1);
//         assertEq(pool.shares(lender2), shares2);
        
//         // Step 2: Borrower1 deposits collateral and borrows
//         uint256 collateralAmount1 = 3000e6; // $3000 USDC
//         uint256 borrowAmount1 = 1e18; // 1 WETH ($2000)
        
//         vm.startPrank(borrower1);
//         usdc.approve(address(orderBook), collateralAmount1);
//         uint256 loanId1 = orderBook.depositAndBorrow(collateralAmount1, borrowAmount1);
//         vm.stopPrank();
        
//         // Verify loan created
//         (address borrower, uint256 collateral, uint256 debt, , , bool repaid) = orderBook.loans(loanId1);
//         assertEq(borrower, borrower1);
//         assertEq(collateral, collateralAmount1);
//         assertEq(debt, borrowAmount1);
//         assertFalse(repaid);
        
//         // Verify pool state after borrow
//         assertEq(pool.totalDebt(), borrowAmount1);
//         assertEq(pool.getAvailableLiquidity(), 49e18);
//         assertEq(weth.balanceOf(borrower1), borrowAmount1);
        
//         // Step 3: Borrower2 also borrows
//         uint256 collateralAmount2 = 4000e6; // $4000 USDC
//         uint256 borrowAmount2 = 1.2e18; // 1.2 WETH ($2400)
        
//         vm.startPrank(borrower2);
//         usdc.approve(address(orderBook), collateralAmount2);
//         uint256 loanId2 = orderBook.depositAndBorrow(collateralAmount2, borrowAmount2);
//         vm.stopPrank();
        
//         // Verify total debt increased
//         assertEq(pool.totalDebt(), borrowAmount1 + borrowAmount2);
//         assertEq(pool.getAvailableLiquidity(), 50e18 - borrowAmount1 - borrowAmount2);
        
//         // Step 4: Check utilization and interest rates
//         uint256 utilization = pool.utilizationRate();
//         uint256 borrowRate = pool.getCurrentBorrowRate();
//         assertGt(utilization, 0);
//         assertGt(borrowRate, pool.baseRate());
        
//         // Step 5: Borrower1 makes partial repayment
//         uint256 repayAmount = 0.3e18;
//         vm.startPrank(borrower1);
//         weth.approve(address(orderBook), repayAmount);
//         orderBook.repay(loanId1, repayAmount);
//         vm.stopPrank();
        
//         // Verify debt reduced
//         (, , uint256 newDebt, , , ) = orderBook.loans(loanId1);
//         assertEq(newDebt, borrowAmount1 - repayAmount);
//         assertEq(pool.totalDebt(), borrowAmount1 + borrowAmount2 - repayAmount);
        
//         // Step 6: Borrower2 fully repays and withdraws collateral
//         vm.startPrank(borrower2);
//         weth.approve(address(orderBook), borrowAmount2);
//         orderBook.repay(loanId2, borrowAmount2);
        
//         uint256 withdrawAmount = 2000e6;
//         orderBook.withdrawCollateral(loanId2, withdrawAmount);
//         vm.stopPrank();
        
//         // Verify loan2 is repaid
//         (, uint256 remainingCollateral, uint256 remainingDebt, , , bool loan2Repaid) = orderBook.loans(loanId2);
//         assertEq(remainingDebt, 0);
//         assertTrue(loan2Repaid);
//         assertEq(remainingCollateral, collateralAmount2 - withdrawAmount);
        
//         // Step 7: Lender1 withdraws some liquidity
//         uint256 withdrawShares = 10e18;
//         vm.startPrank(lender1);
//         uint256 amountOut = pool.withdraw(withdrawShares);
//         vm.stopPrank();
        
//         assertGt(amountOut, 0);
//         assertEq(pool.shares(lender1), shares1 - withdrawShares);
        
//         // Step 8: Time passes and interest accrues
//         vm.warp(block.timestamp + 30 days);
        
//         uint256 debtBefore = pool.totalDebt();
//         uint256 liquidityBefore = pool.totalLiquidity();
        
//         pool.accrueInterest();
        
//         // Verify interest accrued
//         assertGt(pool.totalDebt(), debtBefore);
//         assertGt(pool.totalLiquidity(), liquidityBefore);
//     }

//     function test_LiquidationFlow() public {
//         // Setup: Lender provides liquidity
//         vm.startPrank(lender1);
//         weth.approve(address(pool), 30e18);
//         pool.deposit(30e18);
//         vm.stopPrank();
        
//         // Borrower creates loan at maximum LTV
//         uint256 collateralAmount = 2000e6; // $2000 USDC
//         uint256 borrowAmount = 0.75e18; // 0.75 WETH ($1500, exactly 75% LTV)
        
//         vm.startPrank(borrower1);
//         usdc.approve(address(orderBook), collateralAmount);
//         uint256 loanId = orderBook.depositAndBorrow(collateralAmount, borrowAmount);
//         vm.stopPrank();
        
//         // Verify loan is healthy initially
//         uint256 healthFactor = orderBook.getHealthFactor(loanId);
//         assertGe(healthFactor, 1e18);
        
//         // Price of WETH increases, making loan unhealthy
//         priceOracle.setPrice(address(weth), 2700e18); // WETH price up to $2700
        
//         // Check loan is now unhealthy
//         healthFactor = orderBook.getHealthFactor(loanId);
//         assertLt(healthFactor, 1e18);
        
//         // Liquidator liquidates the loan
//         vm.startPrank(liquidator);
//         weth.approve(address(orderBook), borrowAmount);
//         orderBook.liquidate(loanId);
//         vm.stopPrank();
        
//         // Verify liquidation
//         (, uint256 collateral, uint256 debt, , , bool repaid) = orderBook.loans(loanId);
//         assertEq(debt, 0);
//         assertEq(collateral, 0);
//         assertTrue(repaid);
        
//         // Verify liquidator received collateral
//         assertEq(usdc.balanceOf(liquidator), collateralAmount);
        
//         // Verify pool debt was repaid
//         assertEq(pool.totalDebt(), 0);
//     }

//     function test_MultipleMarketsFlow() public {
//         // Create second market (WETH collateral, USDC borrow)
//         marketFactory.createMarket(
//             address(weth),
//             address(usdc),
//             address(priceOracle),
//             8000 // 80% LTV
//         );
        
//         // Get second market contracts
//         MarketFactory.Market memory market2 = marketFactory.getMarket(address(weth), address(usdc));
//         Pool pool2 = Pool(market2.pool);
//         OrderBook orderBook2 = OrderBook(market2.orderBook);
        
//         // Fund second pool
//         usdc.mint(lender1, 50000e6);
//         vm.startPrank(lender1);
//         usdc.approve(address(pool2), 30000e6);
//         pool2.deposit(30000e6);
//         vm.stopPrank();
        
//         // Use both markets
//         // Market 1: USDC collateral, WETH borrow
//         vm.startPrank(lender2);
//         weth.approve(address(pool), 20e18);
//         pool.deposit(20e18);
//         vm.stopPrank();
        
//         vm.startPrank(borrower1);
//         usdc.approve(address(orderBook), 3000e6);
//         uint256 loan1 = orderBook.depositAndBorrow(3000e6, 1e18);
//         vm.stopPrank();
        
//         // Market 2: WETH collateral, USDC borrow
//         weth.mint(borrower2, 5e18);
//         vm.startPrank(borrower2);
//         weth.approve(address(orderBook2), 2e18);
//         uint256 loan2 = orderBook2.depositAndBorrow(2e18, 2400e6); // $4000 collateral, $2400 borrow
//         vm.stopPrank();
        
//         // Verify both loans exist
//         (, , uint256 debt1, , , ) = orderBook.loans(loan1);
//         (, , uint256 debt2, , , ) = orderBook2.loans(loan2);
//         assertEq(debt1, 1e18);
//         assertEq(debt2, 2400e6);
        
//         // Verify market count
//         assertEq(marketFactory.getMarketCount(), 2);
//     }

//     function test_InterestAccrualOverTime() public {
//         // Setup liquidity and loan
//         vm.startPrank(lender1);
//         weth.approve(address(pool), 50e18);
//         pool.deposit(50e18);
//         vm.stopPrank();
        
//         vm.startPrank(borrower1);
//         usdc.approve(address(orderBook), 4000e6);
//         // uint256 loanId = orderBook.depositAndBorrow(4000e6, 1.5e18);
//         vm.stopPrank();
        
//         uint256 initialDebt = pool.totalDebt();
//         uint256 initialLiquidity = pool.totalLiquidity();
        
//         // Fast forward 1 year
//         vm.warp(block.timestamp + 365 days);
        
//         // Trigger interest accrual
//         pool.accrueInterest();
        
//         // Verify interest accrued
//         uint256 finalDebt = pool.totalDebt();
//         uint256 finalLiquidity = pool.totalLiquidity();
        
//         assertGt(finalDebt, initialDebt);
//         assertGt(finalLiquidity, initialLiquidity);
        
//         // Interest should be roughly equal to debt * rate * time
//         uint256 borrowRate = pool.getCurrentBorrowRate();
//         uint256 expectedInterest = (initialDebt * borrowRate) / 10000; // Approximate annual interest
//         uint256 actualInterest = finalDebt - initialDebt;
        
//         // Allow for some variance due to rounding
//         assertApproxEqRel(actualInterest, expectedInterest, 0.1e18); // 10% tolerance
//     }

//     function test_HighUtilizationScenario() public {
//         // Setup with limited liquidity
//         vm.startPrank(lender1);
//         weth.approve(address(pool), 10e18);
//         pool.deposit(10e18);
//         vm.stopPrank();
        
//         // Multiple borrowers create high utilization
//         uint256[] memory loanIds = new uint256[](3);
        
//         // Borrower 1: 30% utilization
//         vm.startPrank(borrower1);
//         usdc.approve(address(orderBook), 6000e6);
//         loanIds[0] = orderBook.depositAndBorrow(6000e6, 3e18);
//         vm.stopPrank();
        
//         // Borrower 2: Additional 50% utilization (80% total)
//         usdc.mint(borrower2, 10000e6);
//         vm.startPrank(borrower2);
//         usdc.approve(address(orderBook), 10000e6);
//         loanIds[1] = orderBook.depositAndBorrow(10000e6, 5e18);
//         vm.stopPrank();
        
//         // Check high utilization
//         uint256 utilization = pool.utilizationRate();
//         assertEq(utilization, 8000); // 80%
        
//         // Check increased borrow rate
//         uint256 borrowRate = pool.getCurrentBorrowRate();
//         uint256 expectedRate = 200 + (1000 * 8000) / 10000; // baseRate + slope * utilization
//         assertEq(borrowRate, expectedRate);
        
//         // Try to borrow more than available liquidity
//         address borrower3 = makeAddr("borrower3");
//         usdc.mint(borrower3, 5000e6);
//         vm.startPrank(borrower3);
//         usdc.approve(address(orderBook), 5000e6);
        
//         // Should fail due to insufficient liquidity
//         vm.expectRevert("Pool: insufficient liquidity");
//         orderBook.depositAndBorrow(5000e6, 3e18); // Would exceed available liquidity
//         vm.stopPrank();
//     }
// }
