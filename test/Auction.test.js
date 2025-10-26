// test/Auction.test.js
const { expect } = require("chai");
const { ethers, upgrades } = require("hardhat");

describe("NFT Auction Market", function () {
    let auctionFactory;
    let auctionNFT;
    let owner, seller, bidder1, bidder2;

    const ETH_USD_PRICE_FEED = "0x694AA1769357215DE4FAC081bf1f309aDC325306";
    const ERC20_USD_PRICE_FEED = "0x1a81afB8146aeFfCFc5E50e8479e826E7D55b910";

    beforeEach(async function () {
        //获取sepolia测试网络的四个地址，内置有20个地址
        [owner, seller, bidder1, bidder2] = await ethers.getSigners();
        console.log("owner: " + owner.address);
        console.log("seller: " + seller.address);
        console.log("bidder1: " + bidder1.address);
        console.log("bidder2: " + bidder2.address);

        // Deploy AuctionFactory using deployProxy
        const AuctionFactory = await ethers.getContractFactory("AuctionFactory");
        auctionFactory = await upgrades.deployProxy(
            AuctionFactory,
            [ETH_USD_PRICE_FEED, ERC20_USD_PRICE_FEED],
            { initializer: 'initialize' }
        );
        await auctionFactory.waitForDeployment();
        console.log("AuctionFactory deployed to:", await auctionFactory.getAddress());

        // Deploy AuctionNFT (常规部署，不是可升级合约)
        const AuctionNFT = await ethers.getContractFactory("AuctionNFT");
        auctionNFT = await AuctionNFT.deploy("AuctionNFT", "ANFT");
        await auctionNFT.waitForDeployment();
        console.log("AuctionNFT deployed to:", await auctionNFT.getAddress());
    });

    describe("NFT Contract", function () {
        it("Should mint NFT successfully", async function () {
            await auctionNFT.connect(seller).mint(seller.address);
            expect(await auctionNFT.ownerOf(1)).to.equal(seller.address);
        });
    });

    describe("Auction", function () {
        let auction;
        let auctionAddress;
        const reservePrice = ethers.parseEther("1.0"); // 直接使用 ethers.parseEther
        console.log("Auction 111111");
        beforeEach(async function () {
            console.log("Auction 22222");

            const auctionFactoryAddress = await auctionFactory.getAddress();
            const auctionNFTAddress = await auctionNFT.getAddress();

            console.log("auctionFactory address:", auctionFactoryAddress);
            console.log("auctionNFT address:", auctionNFTAddress);

            // Setup: Mint NFT and create auction
            await auctionNFT.connect(seller).mint(seller.address);
            const tokenId = 1;

            await auctionNFT.connect(seller).approve(auctionFactoryAddress, tokenId);
            console.log("Auction 222221 - Approval done");

            const startTime = Math.floor(Date.now() / 1000) + 1; // 1 second from now
            const endTime = startTime + 3600;
            console.log("Auction startTime: " + startTime + ",endTime: " + endTime);
            const tx = await auctionFactory.connect(seller).createAuction(
                auctionNFTAddress,
                tokenId,
                startTime,
                endTime,
                reservePrice,
                0, // ETH
                ethers.ZeroAddress // 使用 ethers.ZeroAddress
            );
            console.log("Auction 333333");
            const receipt = await tx.wait();
            console.log("Transaction receipt:", receipt);

            // 从事件日志中解析拍卖地址
            for (const log of receipt.logs) {
                try {
                    // 使用工厂合约的接口来解析日志
                    const parsedLog = auctionFactory.interface.parseLog(log);
                    if (parsedLog && parsedLog.name === "AuctionCreated") {
                        auctionAddress = parsedLog.args.auction; // 事件中的第一个参数是拍卖地址
                        console.log("Auction address from event:", auctionAddress);
                        break;
                    }
                } catch (error) {
                    // 如果解析失败，继续检查下一个日志
                    continue;
                }
            }

            if (!auctionAddress) {
                throw new Error("Could not find AuctionCreated event in transaction logs");
            }

            console.log("Auction 444444");
            const Auction = await ethers.getContractFactory("Auction");
            auction = await Auction.attach(auctionAddress);
            console.log("Auction 555555");
        });

        it("Should place bid successfully", async function () {
            // Wait for auction to start
            await ethers.provider.send("evm_increaseTime", [2]);
            await ethers.provider.send("evm_mine");

            const bidAmount = ethers.parseEther("1.5"); // 直接使用 ethers.parseEther
            await expect(
                auction.connect(bidder1).placeBid(bidAmount, { value: bidAmount })
            ).to.emit(auction, "BidPlaced");
        });

        it("Should end auction and transfer NFT", async function () {
            // Place bid
            await ethers.provider.send("evm_increaseTime", [2]);
            await ethers.provider.send("evm_mine");

            const bidAmount = ethers.parseEther("1.5"); // 直接使用 ethers.parseEther
            await auction.connect(bidder1).placeBid(bidAmount, { value: bidAmount });

            // End auction
            await ethers.provider.send("evm_increaseTime", [3600]);
            await ethers.provider.send("evm_mine");

            await auction.connect(seller).endAuction();
            //auctionNFT.ownerOf(1)  用于查询特定tokenId的所有者地址
            //ownerOf:ERC721标准函数
            //1:要查询的tokenId
            expect(await auctionNFT.ownerOf(1)).to.equal(bidder1.address);
        });
    });
});