// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

interface IMarketplace {
    struct Order {
        address maker; // maker address
        address taker; // taker address
        address nft; // NFT contract address
        uint256 tokenId; // NFT token ID
        address paymentToken; // ERC20 token address
        uint256 amount; // ERC20 token amount
        uint256 minReceive; // Minimum receive amount
        uint256 nonce; // Nonce
        uint256 deadline; // Order deadline
    }

    struct Permit {
        uint256 value; // Amount for allowance
        uint256 deadline; // Permit deadline
        uint8 v; // ECDSA signature component
        bytes32 r; // ECDSA signature component
        bytes32 s; // ECDSA signature component
    }

    /**
     * @dev Atomically executes two transfers: IERC721 and ERC20 transfers in opposite directions.
     * @param order Order structure
     * @param makerSignature Maker signature
     * @param permitData Permit data for ERC20 token
     * @param recipient NFT receiver address
     */
    function fill(
        Order calldata order,
        bytes calldata makerSignature,
        Permit calldata permitData,
        address recipient
    ) external;

    /**
     * @dev Makes the nonce unusable
     * @param nonce for cancellation
     */
    function cancel(uint256 nonce) external;
}
