// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title Pool
 * @notice Holds lender deposits, issues LP tokens, accrues interest, and manages liquidity
 * @dev This is an MVP implementation of the Pool as described in ARCHITECTURE.md
 */
contract Pool is ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The borrow asset (e.g., WETH)
    address public immutable borrowAsset;

    /// @notice The collateral asset (e.g., USDC)
    address public immutable collateralAsset;

    /// @notice The associated OrderBook contract
    address public orderBook;

    /// @notice Total liquidity available in the pool
    uint256 public totalLiquidity;

    /// @notice Total debt borrowed from the pool
    uint256 public totalDebt;

    /// @notice Total shares issued to lenders
    uint256 public totalShares;

    /// @notice Mapping from lender address to their shares
    mapping(address => uint256) public shares;

    /// @notice Base interest rate (in basis points per year, e.g., 200 = 2%)
    uint256 public baseRate = 200; // 2% base rate

    /// @notice Interest rate slope (in basis points per utilization point, e.g., 1000 = 10% at 100% utilization)
    uint256 public slope = 1000; // 10% slope

    /// @notice Last time interest was accrued
    uint256 public lastAccrualTime;

    /// @notice Accumulated interest index
    uint256 public interestIndex = 1e18; // Start at 1.0

    /// @notice Factory contract that deployed this pool
    address public factory;

    /// @notice Events
    event Deposit(address indexed lender, uint256 amount, uint256 sharesMinted);
    event Withdraw(
        address indexed lender,
        uint256 sharesRedeemed,
        uint256 amountOut
    );
    event Borrow(uint256 amount, uint256 newTotalDebt);
    event Repay(uint256 amount, uint256 newTotalDebt);
    event InterestAccrued(uint256 newIndex, uint256 interestEarned);
    event OrderBookSet(address indexed orderBook);

    /// @notice Modifier to restrict access to OrderBook
    modifier onlyOrderBook() {
        require(msg.sender == orderBook, "Pool: caller is not the orderBook");
        _;
    }

    /// @notice Modifier to restrict access to factory
    modifier onlyFactory() {
        require(msg.sender == factory, "Pool: caller is not the factory");
        _;
    }

    /**
     * @notice Constructor
     * @param _borrowAsset Address of the borrow asset
     * @param _collateralAsset Address of the collateral asset
     */
    constructor(address _borrowAsset, address _collateralAsset) {
        require(_borrowAsset != address(0), "Pool: invalid borrow asset");
        require(
            _collateralAsset != address(0),
            "Pool: invalid collateral asset"
        );

        borrowAsset = _borrowAsset;
        collateralAsset = _collateralAsset;
        factory = msg.sender;
        lastAccrualTime = block.timestamp;
    }

    /**
     * @notice Sets the OrderBook contract address (can only be called by factory)
     * @param _orderBook Address of the OrderBook contract
     */
    function setOrderBook(address _orderBook) external onlyFactory {
        require(_orderBook != address(0), "Pool: invalid orderBook address");
        orderBook = _orderBook;
        emit OrderBookSet(_orderBook);
    }

    /**
     * @notice Deposits borrow asset and mints LP shares
     * @param amount Amount of borrow asset to deposit
     * @return sharesMinted Number of shares minted to the depositor
     */
    function deposit(
        uint256 amount
    ) external nonReentrant returns (uint256 sharesMinted) {
        require(amount > 0, "Pool: deposit amount must be greater than 0");

        // Accrue interest before deposit
        accrueInterest();

        // Calculate shares to mint
        if (totalShares == 0) {
            sharesMinted = amount; // First deposit: 1:1 ratio
        } else {
            sharesMinted = (amount * totalShares) / totalLiquidity;
        }

        require(sharesMinted > 0, "Pool: insufficient deposit amount");

        // Update state
        shares[msg.sender] += sharesMinted;
        totalShares += sharesMinted;
        totalLiquidity += amount;

        // Transfer tokens
        IERC20(borrowAsset).safeTransferFrom(msg.sender, address(this), amount);

        emit Deposit(msg.sender, amount, sharesMinted);
    }

    /**
     * @notice Withdraws borrow asset by burning LP shares
     * @param shareAmount Number of shares to redeem
     * @return amountOut Amount of borrow asset withdrawn
     */
    function withdraw(
        uint256 shareAmount
    ) external nonReentrant returns (uint256 amountOut) {
        require(
            shareAmount > 0,
            "Pool: withdraw amount must be greater than 0"
        );
        require(shares[msg.sender] >= shareAmount, "Pool: insufficient shares");

        // Accrue interest before withdrawal
        accrueInterest();

        // Calculate amount to withdraw
        amountOut = (shareAmount * totalLiquidity) / totalShares;
        require(amountOut > 0, "Pool: insufficient withdrawal amount");
        require(
            amountOut <= getAvailableLiquidity(),
            "Pool: insufficient liquidity"
        );

        // Update state
        shares[msg.sender] -= shareAmount;
        totalShares -= shareAmount;
        totalLiquidity -= amountOut;

        // Transfer tokens
        IERC20(borrowAsset).safeTransfer(msg.sender, amountOut);

        emit Withdraw(msg.sender, shareAmount, amountOut);
    }

    /**
     * @notice Accrues interest on outstanding debt
     */
    function accrueInterest() public {
        uint256 currentTime = block.timestamp;
        uint256 timeDelta = currentTime - lastAccrualTime;

        if (timeDelta == 0 || totalDebt == 0) {
            return;
        }

        // Calculate interest rate
        uint256 borrowRate = getCurrentBorrowRate();

        // Calculate interest accrued (simple interest for MVP)
        uint256 interestAccrued = (totalDebt * borrowRate * timeDelta) /
            (365 days * 10000);

        // Update state
        totalLiquidity += interestAccrued;
        totalDebt += interestAccrued;
        interestIndex =
            (interestIndex * (1e18 + (interestAccrued * 1e18) / totalDebt)) /
            1e18;
        lastAccrualTime = currentTime;

        emit InterestAccrued(interestIndex, interestAccrued);
    }

    /**
     * @notice Called by OrderBook when a borrow occurs
     * @param amount Amount being borrowed
     */
    function onBorrow(uint256 amount) external onlyOrderBook {
        require(amount > 0, "Pool: borrow amount must be greater than 0");
        require(
            amount <= getAvailableLiquidity(),
            "Pool: insufficient liquidity"
        );

        // Accrue interest before borrow
        accrueInterest();

        // Update state
        totalDebt += amount;

        // Transfer tokens to OrderBook (which will forward to borrower)
        IERC20(borrowAsset).safeTransfer(orderBook, amount);

        emit Borrow(amount, totalDebt);
    }

    /**
     * @notice Called by OrderBook when a repayment occurs
     * @param amount Amount being repaid
     */
    function onRepay(uint256 amount) external onlyOrderBook {
        require(amount > 0, "Pool: repay amount must be greater than 0");

        // Accrue interest before repayment
        accrueInterest();

        // Update state
        totalDebt = totalDebt > amount ? totalDebt - amount : 0;

        // Receive tokens from OrderBook
        IERC20(borrowAsset).safeTransferFrom(orderBook, address(this), amount);

        emit Repay(amount, totalDebt);
    }

    /**
     * @notice Calculates current utilization rate
     * @return utilization Utilization rate in basis points (0-10000)
     */
    function utilizationRate() external view returns (uint256 utilization) {
        if (totalLiquidity == 0) {
            return 0;
        }
        return (totalDebt * 10000) / totalLiquidity;
    }

    /**
     * @notice Calculates current borrow rate
     * @return rate Current borrow rate in basis points per year
     */
    function getCurrentBorrowRate() public view returns (uint256 rate) {
        if (totalLiquidity == 0) {
            return baseRate;
        }

        uint256 utilization = (totalDebt * 10000) / totalLiquidity;
        return baseRate + (slope * utilization) / 10000;
    }

    /**
     * @notice Gets available liquidity for borrowing
     * @return available Available liquidity amount
     */
    function getAvailableLiquidity() public view returns (uint256 available) {
        return totalLiquidity > totalDebt ? totalLiquidity - totalDebt : 0;
    }

    /**
     * @notice Gets lender information
     * @param lender Address of the lender
     * @return lenderShares Number of shares owned by lender
     * @return lenderBalance Underlying balance of lender
     */
    function getLenderInfo(
        address lender
    ) external view returns (uint256 lenderShares, uint256 lenderBalance) {
        lenderShares = shares[lender];
        if (totalShares == 0) {
            lenderBalance = 0;
        } else {
            lenderBalance = (lenderShares * totalLiquidity) / totalShares;
        }
    }
}
