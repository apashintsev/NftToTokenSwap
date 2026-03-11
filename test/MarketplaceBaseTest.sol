// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/Marketplace.sol";
import "../src/IMarketplace.sol";
import "./mocks/StandardERC20.sol";
import "./mocks/StandardERC721.sol";

/// @notice Base test contract with common setup and helper functions
contract MarketplaceBaseTest is Test {
    // Common contract instances
    Marketplace public marketplace;
    StandardERC20 public erc20;
    StandardERC721 public erc721;

    // Common private keys and addresses
    uint256 public makerPrivateKey = 1234567;
    uint256 public takerPrivateKey = 7654321;
    address public maker;
    address public taker;
    address public recipient = makeAddr("recipient");

    // Common constants
    uint256 public constant TOKEN_ID = 1;
    uint256 public constant AMOUNT = 100 * 10 ** 18;
    uint256 public constant MIN_RECEIVE = 100 * 10 ** 18;
    uint256 public constant NONCE = 1;

    /// @notice Common setup for all marketplace tests
    function setUp() public virtual {
        marketplace = new Marketplace();
        erc20 = new StandardERC20();
        erc721 = new StandardERC721(address(this));

        // derive addresses from private keys
        maker = vm.addr(makerPrivateKey);
        taker = vm.addr(takerPrivateKey);

        // mint tokens
        erc20.mint(taker, AMOUNT * 2);
        erc721.safeMint(maker, TOKEN_ID);

        // maker approves marketplace for NFT
        vm.prank(maker);
        erc721.setApprovalForAll(address(marketplace), true);
    }

    modifier usePrank(address user) {
        vm.startPrank(user);
        _;
        vm.stopPrank();
    }

    /**
     * @dev Helper function to create EIP-712 signature for order
     * @param marketplaceContract Marketplace contract instance
     * @param order Order to sign
     * @param signerPrivateKey Private key of the signer
     * @return digest EIP-712 digest
     * @return signature Signature bytes
     */
    function _signOrder(
        Marketplace marketplaceContract,
        IMarketplace.Order memory order,
        uint256 signerPrivateKey
    ) internal view returns (bytes32 digest, bytes memory signature) {
        digest = marketplaceContract.getOrderDigest(order);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(signerPrivateKey, digest);
        signature = abi.encodePacked(r, s, v);
    }

    /**
     * @dev Helper function to approve ERC20 token for marketplace
     * @param token ERC20 token to approve
     * @param marketplaceAddress Marketplace contract address
     * @param approver Address that approves
     * @param amount Amount to approve
     */
    function _approveERC20(
        IERC20 token,
        address marketplaceAddress,
        address approver,
        uint256 amount
    ) internal {
        vm.prank(approver);
        token.approve(marketplaceAddress, amount);
    }

    /**
     * @dev Helper function to create order
     * @param orderMaker Maker address
     * @param orderTaker Taker address (address(0) for open order)
     * @param nft NFT contract address
     * @param tokenId NFT token ID
     * @param paymentToken Payment token address
     * @param amount Payment amount
     * @param minReceive Minimum receive amount
     * @param nonce Nonce
     * @param deadline Deadline timestamp
     * @return Order structure
     */
    function _createOrder(
        address orderMaker,
        address orderTaker,
        address nft,
        uint256 tokenId,
        address paymentToken,
        uint256 amount,
        uint256 minReceive,
        uint256 nonce,
        uint256 deadline
    ) internal pure returns (IMarketplace.Order memory) {
        return
            IMarketplace.Order({
                maker: orderMaker,
                taker: orderTaker,
                nft: nft,
                tokenId: tokenId,
                paymentToken: paymentToken,
                amount: amount,
                minReceive: minReceive,
                nonce: nonce,
                deadline: deadline
            });
    }

    /**
     * @dev Helper function to get EIP-712 digest for ERC20Permit
     * @param token ERC20Permit token address
     * @param owner Token owner
     * @param spender Spender address
     * @param value Permit value
     * @param deadline Permit deadline
     * @return EIP-712 digest
     */
    function _getPermitDigest(
        address token,
        address owner,
        address spender,
        uint256 value,
        uint256 deadline
    ) internal view virtual returns (bytes32) {
        bytes32 PERMIT_TYPEHASH = keccak256(
            "Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"
        );

        uint256 nonce = IERC20Permit(token).nonces(owner);
        bytes32 structHash = keccak256(
            abi.encode(PERMIT_TYPEHASH, owner, spender, value, nonce, deadline)
        );

        bytes32 domainSeparator = IERC20Permit(token).DOMAIN_SEPARATOR();
        return
            keccak256(
                abi.encodePacked("\x19\x01", domainSeparator, structHash)
            );
    }
}
