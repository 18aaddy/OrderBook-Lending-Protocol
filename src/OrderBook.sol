// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

interface IPriceOracle {
    function getPrice(address asset) external view returns (uint256);
}

interface IPool {
    function onBorrow(uint256 amount) external;

    function onRepay(uint256 amount) external;

    function getCurrentBorrowRate() external view returns (uint256);
}

contract OrderBook {
    using SafeERC20 for IERC20;

    event LoanCreated(
        uint256 indexed loanId,
        address indexed borrower,
        uint256 collateral,
        uint256 debt,
        uint256 rate
    );
    event LoanRepaid(
        uint256 indexed loanId,
        address indexed borrower,
        uint256 amountRepaid,
        uint256 debtRemaining
    );
    event CollateralWithdrawn(
        uint256 indexed loanId,
        address indexed borrower,
        uint256 amount
    );
    event Liquidated(
        uint256 indexed loanId,
        address indexed liquidator,
        uint256 debtRepaid,
        uint256 collateralSeized
    );

    error InvalidLTV();
    error NotOwner();
    error LoanNotHealthy();
    error InvalidLoan();
    error LoanAlreadyRepaid();
    error InsufficientRepayAmount();
    error CollateralLocked();
    error InvalidAddress();
    error InvalidAmount();

    address public immutable collateralAsset;
    address public immutable borrowAsset;
    address public immutable pool;
    address public immutable priceOracle;
    uint256 public immutable maxLTV;
    uint256 public loanIdCounter;

    struct Loan {
        address borrower;
        uint256 collateral;
        uint256 debt;
        uint256 rate;
        uint256 lastAccrued; // timestamp
        bool repaid;
    }

    mapping(uint256 => Loan) public loans;

    constructor(
        address _collateralAsset,
        address _borrowAsset,
        address _pool,
        // address _priceOracle,
        uint256 _maxLTV
    ) {
        if (
            _collateralAsset == address(0) || _borrowAsset == address(0)
        ){
            revert InvalidAddress();
        }
        if(
            _pool == address(0) /*|| _priceOracle == address(0),
            */
        ) {revert InvalidAddress();}
        collateralAsset = _collateralAsset;
        borrowAsset = _borrowAsset;
        pool = _pool;
        // priceOracle = _priceOracle;
        maxLTV = _maxLTV;
    }

     /**
     * @notice Deposit collateral and borrow from pool in a single transaction
     * @param collateralAmount Amount of collateral asset to deposit (e.g., USDC)
     * @param borrowAmount Amount of borrow asset to borrow from pool (e.g., WETH)
     * @return loanId Unique identifier for the newly created loan
     */
    function depositAndBorrow(uint256 collateralAmount, uint256 borrowAmount) external returns (uint256 loanId) {
        if(collateralAmount == 0) {
            revert InvalidAmount();
        }
        if (borrowAmount == 0){
            revert InvalidAmount();
        }

        IERC20(collateralAsset).safeTransferFrom(msg.sender, address(this), collateralAmount);

        uint256 priceCollateral = IPriceOracle(priceOracle).getPrice(collateralAsset);
        uint256 priceBorrow = IPriceOracle(priceOracle).getPrice(borrowAsset);

        uint256 collateralValueUSD = (collateralAmount * priceCollateral) / 1e18;
        uint256 borrowValueUSD = (borrowAmount * priceBorrow) / 1e18;

        uint256 newLTV = (borrowValueUSD * 1e18) / collateralValueUSD;
        if (newLTV > maxLTV) revert InvalidLTV();

        uint256 borrowRate = IPool(pool).getCurrentBorrowRate();

        loans[loanId] = Loan({
            borrower: msg.sender,
            collateral: collateralAmount,
            debt: borrowAmount,
            rate: borrowRate,
            lastAccrued: block.timestamp,
            repaid: false
        });

        IPool(pool).onBorrow(borrowAmount);

        IERC20(borrowAsset).safeTransfer(msg.sender, borrowAmount);

        emit LoanCreated(loanId, msg.sender, collateralAmount, borrowAmount, borrowRate);
        return loanId;
    }

    /**
     * @notice Repay part or full loan debt
     * @param loanId Loan ID to repay
     * @param repayAmount Amount to repay in borrow asset
     */
    function repay(uint256 loanId, uint256 repayAmount) external {
        Loan storage loan = loans[loanId];
        if (loan.borrower != msg.sender) revert NotOwner();
        if (loan.repaid) revert LoanAlreadyRepaid();
        if (repayAmount == 0) revert InsufficientRepayAmount();

        // _accrueInterest(loanId);

        if (repayAmount > loan.debt) {
            repayAmount = loan.debt; 
        }

        IERC20(borrowAsset).safeTransferFrom(msg.sender, address(this), repayAmount);

        loan.debt -= repayAmount;

        IPool(pool).onRepay(repayAmount);

        if (loan.debt == 0) {
            loan.repaid = true;
        }

        emit LoanRepaid(loanId, msg.sender, repayAmount, loan.debt);
    }

    /**
     * @notice Withdraw collateral after the loan is fully repaid
     * @param loanId Loan ID to withdraw collateral from
     * @param amount Amount of collateral asset to withdraw
     */
    function withdrawCollateral(uint256 loanId, uint256 amount) external {
        Loan storage loan = loans[loanId];
        if (loan.borrower != msg.sender) revert NotOwner();
        if (!loan.repaid) revert CollateralLocked();
        if (amount == 0 || amount > loan.collateral) revert InvalidLTV();

        loan.collateral -= amount;

        IERC20(collateralAsset).safeTransfer(msg.sender, amount);

        emit CollateralWithdrawn(loanId, msg.sender, amount);
    }

    // function _accrueInterest(uint256 loanId) internal {
    //     Loan storage loan = loans[loanId];
    //     if (loan.repaid) return;

    //     uint256 timeElapsed = block.timestamp - loan.lastAccrued;
    //     if (timeElapsed == 0) return;

    //     // Simple interest calculation: debt * rate * time / (seconds per year)
    //     uint256 secondsPerYear = 365 * 24 * 60 * 60;
    //     uint256 interestAccrued = (loan.debt * loan.rate * timeElapsed) / (1e18 * secondsPerYear);

    //     loan.debt += interestAccrued;
    //     loan.lastAccrued = block.timestamp;
    // }

     /**
     * @notice Liquidate an unhealthy loan by repaying its debt and seizing collateral.
     * @param loanId Loan ID to liquidate
     */
    function liquidate(uint256 loanId) external {
        Loan storage loan = loans[loanId];
        if (loan.repaid) revert LoanAlreadyRepaid();

        // _accrueInterest(loanId);

        uint256 healthFactor = getHealthFactor(loanId);
        if (healthFactor >= 1e18) revert LoanNotHealthy();

        uint256 debtToRepay = loan.debt;
        IERC20(borrowAsset).safeTransferFrom(msg.sender, address(this), debtToRepay);

        loan.debt = 0;
        loan.repaid = true;

        IPool(pool).onRepay(debtToRepay);

        uint256 collateralToSeize = loan.collateral;
        loan.collateral = 0;
        IERC20(collateralAsset).safeTransfer(msg.sender, collateralToSeize);

        emit Liquidated(loanId, msg.sender, debtToRepay, collateralToSeize);
    }

    /**
     * @notice Returns the health factor of a loan.
     * @dev healthFactor = (collateralValueUSD / debtValueUSD) scaled by 1e18.
     *      healthFactor >= 1.0 means healthy loan; below 1 means undercollateralized.
     * @param loanId Loan to lookup
     */
    function getHealthFactor(uint256 loanId) public view returns (uint256) {
        Loan memory loan = loans[loanId];
        if (loan.debt == 0) return type(uint256).max;

        uint256 collateralUSD = (loan.collateral * IPriceOracle(priceOracle).getPrice(collateralAsset)) / 1e18;
        uint256 debtUSD = (loan.debt * IPriceOracle(priceOracle).getPrice(borrowAsset)) / 1e18;

        return (collateralUSD * 1e18) / debtUSD;
    }

    /**
     * @notice Preview the borrow rate for a given borrow amount
     */
    function previewBorrowRate() external view returns (uint256) {
        return IPool(pool).getCurrentBorrowRate();
    }

}