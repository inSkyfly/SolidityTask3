// scripts/deploy.js
const { ethers, upgrades } = require("hardhat");

async function main() {
  // Sepolia Chainlink Price Feed addresses
  const ETH_USD_PRICE_FEED = "0x694AA1769357215DE4FAC081bf1f309aDC325306"; // Sepolia ETH/USD
  const ERC20_USD_PRICE_FEED = "0x1a81afB8146aeFfCFc5E50e8479e826E7D55b910"; // Sepolia DAI/USD (example)

  console.log("Deploying AuctionFactory...");
  
  const AuctionFactory = await ethers.getContractFactory("AuctionFactory");
  const auctionFactory = await upgrades.deployProxy(
    AuctionFactory,
    [ETH_USD_PRICE_FEED, ERC20_USD_PRICE_FEED],
    { initializer: 'initialize' }
  );
  
  await auctionFactory.deployed();
  console.log("AuctionFactory deployed to:", auctionFactory.address);

  console.log("Deploying AuctionNFT...");
  const AuctionNFT = await ethers.getContractFactory("AuctionNFT");
  const auctionNFT = await AuctionNFT.deploy("AuctionNFT", "ANFT");
  await auctionNFT.deployed();
  console.log("AuctionNFT deployed to:", auctionNFT.address);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });