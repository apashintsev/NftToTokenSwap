// SPDX-License-Identifier: MIT
// Compatible with OpenZeppelin Contracts ^5.5.0
pragma solidity ^0.8.33;

import {ERC20} from "@openzeppelin/token/ERC20/ERC20.sol";

contract StandardERC20 is ERC20 {
    constructor() ERC20("StandardERC20WithPermit", "SET") {}

    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }
}
