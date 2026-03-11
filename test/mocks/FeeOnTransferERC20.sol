// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {ERC20} from "@openzeppelin/token/ERC20/ERC20.sol";

/**
 * @dev Mock ERC20 token with fee-on-transfer mechanism
 * Charges a fee percentage on every transfer
 */
contract FeeOnTransferERC20 is ERC20 {
    uint256 public constant FEE_BASIS_POINTS = 100; // 1% fee
    uint256 public constant BASIS_POINTS = 10000;

    constructor() ERC20("FeeOnTransferERC20", "FEE") {}

    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }

    /**
     * @dev Override transferFrom to charge fee on transfer
     */
    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) public override returns (bool) {
        address spender = _msgSender();
        _spendAllowance(from, spender, amount);

        uint256 fee = (amount * FEE_BASIS_POINTS) / BASIS_POINTS;
        uint256 amountAfterFee = amount - fee;

        _transfer(from, to, amountAfterFee);
        if (fee > 0) {
            _transfer(from, address(this), fee);
        }

        return true;
    }

    /**
     * @dev Override transfer to charge fee on transfer
     */
    function transfer(
        address to,
        uint256 amount
    ) public override returns (bool) {
        address owner = _msgSender();
        uint256 fee = (amount * FEE_BASIS_POINTS) / BASIS_POINTS;
        uint256 amountAfterFee = amount - fee;

        _transfer(owner, to, amountAfterFee);
        if (fee > 0) {
            _transfer(owner, address(this), fee);
        }

        return true;
    }
}
