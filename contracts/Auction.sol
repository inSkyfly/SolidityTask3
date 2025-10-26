// contracts/Auction.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";

contract Auction is Initializable, OwnableUpgradeable {
    enum AuctionStatus { Active, Ended, Cancelled }
    enum PaymentCurrency { ETH, ERC20 }

    struct AuctionInfo {
        address seller;
        address nftContract;
        uint256 tokenId;
        uint256 startTime;
        uint256 endTime;
        uint256 reservePrice;
        PaymentCurrency paymentCurrency;
        address erc20Token;
        address highestBidder;
        uint256 highestBid;
        AuctionStatus status;
    }

    AuctionInfo public auction;
    mapping(address => uint256) public bids;

    // Chainlink Price Feeds
    address public ethUsdPriceFeed;
    address public erc20UsdPriceFeed;

    event AuctionCreated(
        address indexed seller,
        address indexed nftContract,
        uint256 tokenId,
        uint256 startTime,
        uint256 endTime,
        uint256 reservePrice,
        PaymentCurrency paymentCurrency
    );

    event BidPlaced(address indexed bidder, uint256 amount);
    event AuctionEnded(address indexed winner, uint256 amount);
    event AuctionCancelled();

    function initialize(
        address _seller,
        address _nftContract,
        uint256 _tokenId,
        uint256 _startTime,
        uint256 _endTime,
        uint256 _reservePrice,
        PaymentCurrency _paymentCurrency,
        address _erc20Token,
        address _ethUsdPriceFeed,
        address _erc20UsdPriceFeed
    ) public initializer {
        __Ownable_init();
        transferOwnership(_seller);

        require(_endTime > _startTime, "End time must be after start time");
        require(_reservePrice > 0, "Reserve price must be greater than 0");

        auction = AuctionInfo({
            seller: _seller,
            nftContract: _nftContract,
            tokenId: _tokenId,
            startTime: _startTime,
            endTime: _endTime,
            reservePrice: _reservePrice,
            paymentCurrency: _paymentCurrency,
            erc20Token: _erc20Token,
            highestBidder: address(0),
            highestBid: 0,
            status: AuctionStatus.Active
        });

        ethUsdPriceFeed = _ethUsdPriceFeed;
        erc20UsdPriceFeed = _erc20UsdPriceFeed;

        emit AuctionCreated(
            _seller,
            _nftContract,
            _tokenId,
            _startTime,
            _endTime,
            _reservePrice,
            _paymentCurrency
        );
    }

    function placeBid(uint256 _amount) external payable {
        require(auction.status == AuctionStatus.Active, "Auction not active");
        require(block.timestamp >= auction.startTime, "Auction not started");
        require(block.timestamp <= auction.endTime, "Auction ended");
        
        uint256 bidAmount;
        if (auction.paymentCurrency == PaymentCurrency.ETH) {
            require(msg.value == _amount, "ETH amount mismatch");
            bidAmount = msg.value;
        } else {
            require(IERC20(auction.erc20Token).transferFrom(msg.sender, address(this), _amount), "ERC20 transfer failed");
            bidAmount = _amount;
        }

        require(bidAmount > auction.highestBid, "Bid must be higher than current bid");
        require(bidAmount >= auction.reservePrice, "Bid must meet reserve price");

        // Refund previous highest bidder
        if (auction.highestBidder != address(0)) {
            _refundBid(auction.highestBidder, auction.highestBid);
        }

        auction.highestBidder = msg.sender;
        auction.highestBid = bidAmount;
        bids[msg.sender] = bidAmount;

        emit BidPlaced(msg.sender, bidAmount);
    }

    function _refundBid(address _bidder, uint256 _amount) internal {
        if (auction.paymentCurrency == PaymentCurrency.ETH) {
            payable(_bidder).transfer(_amount);
        } else {
            IERC20(auction.erc20Token).transfer(_bidder, _amount);
        }
    }

    function endAuction() external {
        require(auction.status == AuctionStatus.Active, "Auction not active");
        require(block.timestamp > auction.endTime, "Auction not ended");
        require(msg.sender == auction.seller || msg.sender == owner(), "Only seller or owner can end auction");

        if (auction.highestBidder != address(0)) {
            // Transfer NFT to highest bidder
            IERC721(auction.nftContract).transferFrom(address(this), auction.highestBidder, auction.tokenId);
            
            // Transfer funds to seller
            if (auction.paymentCurrency == PaymentCurrency.ETH) {
                payable(auction.seller).transfer(auction.highestBid);
            } else {
                IERC20(auction.erc20Token).transfer(auction.seller, auction.highestBid);
            }

            auction.status = AuctionStatus.Ended;
            emit AuctionEnded(auction.highestBidder, auction.highestBid);
        } else {
            // No bids, return NFT to seller
            IERC721(auction.nftContract).transferFrom(address(this), auction.seller, auction.tokenId);
            auction.status = AuctionStatus.Ended;
            emit AuctionCancelled();
        }
    }

    function cancelAuction() external onlyOwner {
        require(auction.status == AuctionStatus.Active, "Auction not active");
        
        // Refund highest bidder if exists
        if (auction.highestBidder != address(0)) {
            _refundBid(auction.highestBidder, auction.highestBid);
        }
        
        // Return NFT to seller
        IERC721(auction.nftContract).transferFrom(address(this), auction.seller, auction.tokenId);
        
        auction.status = AuctionStatus.Cancelled;
        emit AuctionCancelled();
    }

    // Chainlink Price Feed functions
    function getEthPriceInUSD() public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(ethUsdPriceFeed);
        (, int256 price, , , ) = priceFeed.latestRoundData();
        return uint256(price) * 1e10; // Convert to 18 decimals
    }

    function getERC20PriceInUSD() public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(erc20UsdPriceFeed);
        (, int256 price, , , ) = priceFeed.latestRoundData();
        return uint256(price) * 1e10; // Convert to 18 decimals
    }

    function getBidValueInUSD(uint256 bidAmount) public view returns (uint256) {
        if (auction.paymentCurrency == PaymentCurrency.ETH) {
            return (bidAmount * getEthPriceInUSD()) / 1e18;
        } else {
            return (bidAmount * getERC20PriceInUSD()) / 1e18;
        }
    }

    function getAuctionInfo() public view returns (AuctionInfo memory) {
        return auction;
    }
}