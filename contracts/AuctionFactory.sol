// contracts/AuctionFactory.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "./Auction.sol";

contract AuctionFactory is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    address[] public auctions;
    mapping(address => bool) public isAuction;
    mapping(address => address[]) public userAuctions;

    // Chainlink Price Feed addresses
    address public ethUsdPriceFeed;
    address public erc20UsdPriceFeed;

    event AuctionCreated(
        address indexed auction,
        address indexed seller,
        address nftContract,
        uint256 tokenId
    );

    function initialize(
        address _ethUsdPriceFeed,
        address _erc20UsdPriceFeed
    ) public initializer {
        __Ownable_init();
        __UUPSUpgradeable_init();

        ethUsdPriceFeed = _ethUsdPriceFeed;
        erc20UsdPriceFeed = _erc20UsdPriceFeed;
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    function createAuction(
        address _nftContract,
        uint256 _tokenId,
        uint256 _startTime,
        uint256 _endTime,
        uint256 _reservePrice,
        Auction.PaymentCurrency _paymentCurrency,
        address _erc20Token
    ) external returns (address) {
        Auction auction = new Auction();
        address auctionAddress = address(auction);

        //由卖家(msg.sender)转移NFT到拍卖合约
        IERC721(_nftContract).transferFrom(
            msg.sender,
            auctionAddress,
            _tokenId
        );

        auction.initialize(
            msg.sender,
            _nftContract,
            _tokenId,
            _startTime,
            _endTime,
            _reservePrice,
            _paymentCurrency,
            _erc20Token,
            ethUsdPriceFeed,
            erc20UsdPriceFeed
        );

        auctions.push(address(auction));
        isAuction[address(auction)] = true;
        userAuctions[msg.sender].push(address(auction));

        emit AuctionCreated(
            address(auction),
            msg.sender,
            _nftContract,
            _tokenId
        );
        return address(auction);
    }

    function getAllAuctions() external view returns (address[] memory) {
        return auctions;
    }

    function getUserAuctions(
        address user
    ) external view returns (address[] memory) {
        return userAuctions[user];
    }

    function getAuctionsCount() external view returns (uint256) {
        return auctions.length;
    }

    function setPriceFeeds(
        address _ethUsdPriceFeed,
        address _erc20UsdPriceFeed
    ) external onlyOwner {
        ethUsdPriceFeed = _ethUsdPriceFeed;
        erc20UsdPriceFeed = _erc20UsdPriceFeed;
    }
}
