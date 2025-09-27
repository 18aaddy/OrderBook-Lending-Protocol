# 🏦 Order Book Lending Protocol (Minimal MVP)

## 📌 Overview
This project implements a **minimal on-chain lending protocol** that combines **pool-based passive lending** with an **order book–style borrower interface**.

- **Collateral Asset ($C)**: e.g., USDC (locked by borrower).
- **Borrow Asset ($B)**: e.g., WETH (lent out by liquidity providers).
- **Pools**: Hold borrow-asset liquidity, issue LP tokens to lenders, and set rates based on utilization.
- **OrderBook**: Handles borrower interactions, matches them against pool liquidity, enforces LTV and liquidation.
- **MarketFactory**: Deploys and manages new markets (Pool + OrderBook for a given pair).
- **PriceOracle**: External module for price feeds.

---

## ⚙️ Contracts & Responsibilities

### 1. `MarketFactory`
**Purpose:**  
Deploys new lending markets consisting of a `Pool` and an `OrderBook`.

**State Variables:**
- `struct Market { address collateral; address borrow; address pool; address orderBook; address oracle; uint256 baseLTV; }`
- `mapping(bytes32 => Market) public markets` — keyed by `keccak256(collateral, borrow)`.

**Functions:**
- `createMarket(address collateral, address borrow, address oracle, uint256 baseLTV)`  
  → Deploys `Pool` + `OrderBook`, registers the market.
- `getMarket(address collateral, address borrow)`  
  → Returns market info.
- `allMarkets()`  
  → Returns list of all active markets.

---

### 2. `Pool` (per market)
**Purpose:**  
Holds lender deposits (borrow asset, e.g., WETH), issues LP tokens, accrues interest, and updates liquidity in `OrderBook`.

**State Variables:**
- `address public borrowAsset`
- `address public collateralAsset`
- `address public orderBook`
- `uint256 public totalLiquidity`
- `uint256 public totalDebt`
- `uint256 public totalShares`
- `mapping(address => uint256) public shares`
- Interest rate model params:  
  - `uint256 public baseRate`  
  - `uint256 public slope`

**Functions:**
- **Lender Actions**
  - `deposit(uint256 amount) external returns (uint256 sharesMinted)`
  - `withdraw(uint256 shareAmount) external returns (uint256 amountOut)`

- **Pool Maintenance**
  - `accrueInterest() external`
  - `rebalance() external`
  - `utilizationRate() external view returns (uint256)`
  - `getCurrentBorrowRate() external view returns (uint256)`

- **Borrower Hooks (called by OrderBook)**
  - `onBorrow(uint256 amount) external`
  - `onRepay(uint256 amount) external`

---

### 3. `OrderBook` (per market)
**Purpose:**  
Handles borrower interactions (borrow, repay, collateral management), enforces LTV and liquidation.

**State Variables:**
- `address public collateralAsset`
- `address public borrowAsset`
- `address public pool`
- `address public priceOracle`

- `struct Loan { address borrower; uint256 collateral; uint256 debt; uint256 rate; uint256 lastAccrued; }`
- `mapping(uint256 => Loan) public loans`
- `uint256 public loanIdCounter`

**Functions:**
- **Borrower Actions**
  - `depositAndBorrow(uint256 collateralAmount, uint256 borrowAmount) external returns (uint256 loanId)`
  - `repay(uint256 loanId, uint256 repayAmount) external`
  - `withdrawCollateral(uint256 loanId, uint256 amount) external`

- **Risk / Liquidation**
  - `liquidate(uint256 loanId) external`

- **Views**
  - `getHealthFactor(uint256 loanId) external view returns (uint256)`
  - `previewBorrowRate(uint256 amount) external view returns (uint256)`
  - `currentLTV(uint256 loanId) external view returns (uint256)`

---

### 4. `PriceOracle` (external)
**Purpose:**  
Provides price feeds for collateral and borrow assets.

**Functions:**
- `getPrice(address asset) external view returns (uint256 priceInUSD)`

---

## 🔄 System Flow

### Lender
1. Calls `Pool.deposit(WETH)`  
2. Receives `lpWETH` (shares).  
3. Can withdraw later with `Pool.withdraw()`, receiving WETH + interest/fees.

### Borrower
1. Calls `OrderBook.depositAndBorrow(USDC, borrowAmountInWETH)`.  
2. USDC is locked as collateral.  
3. Pool transfers WETH to borrower (via `onBorrow`).  

### Repayment
1. Borrower calls `OrderBook.repay()`.  
2. Debt decreases; USDC collateral is released.  
3. If fully repaid → borrower can withdraw all collateral.

### Liquidation
1. Anyone can call `OrderBook.liquidate(loanId)` if loan LTV exceeds threshold.  
2. Liquidator repays debt → seizes collateral.

---

## 📊 Interest Rate Model (Minimal)
- **Utilization:** `U = totalDebt / totalLiquidity`  
- **Borrow Rate:** `rate = baseRate + slope * U`  
- Pool recalculates rate in `rebalance()` and updates OrderBook offers.  

---

## ✅ Deliverables for MVP
- `MarketFactory.sol`  
- `Pool.sol`  
- `OrderBook.sol`  
- `PriceOracle.sol` (stubbed or connected to Chainlink/Uniswap TWAP)  
- `LP Token` logic (can be an ERC20 implemented inside `Pool`).  
