// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title MockPriceOracle
 * @notice Mock price oracle for testing purposes
 */
contract MockPriceOracle {
    mapping(address => uint256) private prices;
    address public owner;

    event PriceUpdated(address indexed asset, uint256 price);

    modifier onlyOwner() {
        require(msg.sender == owner, "MockPriceOracle: not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /**
     * @notice Get price of an asset in USD (18 decimals)
     * @param asset Address of the asset
     * @return price Price in USD with 18 decimals
     */
    function getPrice(address asset) external view returns (uint256 price) {
        price = prices[asset];
        require(price > 0, "MockPriceOracle: price not set");
    }

    /**
     * @notice Set price for an asset (only owner)
     * @param asset Address of the asset
     * @param price Price in USD with 18 decimals
     */
    function setPrice(address asset, uint256 price) external onlyOwner {
        require(asset != address(0), "MockPriceOracle: invalid asset");
        require(price > 0, "MockPriceOracle: invalid price");

        prices[asset] = price;
        emit PriceUpdated(asset, price);
    }

    /**
     * @notice Set multiple prices at once
     * @param assets Array of asset addresses
     * @param priceList Array of prices corresponding to assets
     */
    function setPrices(
        address[] calldata assets,
        uint256[] calldata priceList
    ) external onlyOwner {
        require(
            assets.length == priceList.length,
            "MockPriceOracle: length mismatch"
        );

        for (uint256 i = 0; i < assets.length; i++) {
            require(assets[i] != address(0), "MockPriceOracle: invalid asset");
            require(priceList[i] > 0, "MockPriceOracle: invalid price");

            prices[assets[i]] = priceList[i];
            emit PriceUpdated(assets[i], priceList[i]);
        }
    }

    /**
     * @notice Transfer ownership
     * @param newOwner New owner address
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "MockPriceOracle: invalid new owner");
        owner = newOwner;
    }
}
