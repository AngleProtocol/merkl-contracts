// SPDX-License-Identifier: GPL-3.0

pragma solidity ^0.8.17;

import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import { Distributor } from "../Distributor.sol";
import { IAccessControlManager } from "../interfaces/IAccessControlManager.sol";
import { Errors } from "../utils/Errors.sol";

/// @title GatedMockToken
/// @author Merkl SAS
/// @notice Test token which can only be minted by Merkl guardians and by the minters they approve
/// @dev Unlike `MockToken`, there is deliberately no way to move or burn someone else's tokens without their approval,
/// as this would allow anyone to get test tokens without being a minter
contract GatedMockToken is ERC20 {
    /// @notice `AccessControlManager` of the Merkl deployment, read from the `Distributor` at construction
    IAccessControlManager public immutable accessControlManager;

    /// @notice Addresses allowed to mint on top of the governor and guardians
    mapping(address => bool) public minters;

    uint8 private immutable _decimals;

    event MinterAdded(address indexed minter);
    event MinterRemoved(address indexed minter);

    constructor(string memory name_, string memory symbol_, uint8 decimals_, address distributor) ERC20(name_, symbol_) {
        IAccessControlManager _accessControlManager = Distributor(distributor).accessControlManager();
        if (address(_accessControlManager) == address(0)) revert Errors.ZeroAddress();
        accessControlManager = _accessControlManager;
        _decimals = decimals_;
    }

    /// @notice Restricts access to governors and guardians
    modifier onlyGuardian() {
        if (!accessControlManager.isGovernorOrGuardian(msg.sender)) revert Errors.NotGovernorOrGuardian();
        _;
    }

    /// @notice Restricts access to approved minters, governors and guardians
    modifier onlyMinterOrGuardian() {
        if (!minters[msg.sender] && !accessControlManager.isGovernorOrGuardian(msg.sender)) revert Errors.NotTrusted();
        _;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    /// @notice Mints `amount` tokens to `account`
    function mint(address account, uint256 amount) external onlyMinterOrGuardian {
        _mint(account, amount);
    }

    /// @notice Burns `amount` tokens from the caller
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }

    /// @notice Allows `minter` to mint tokens
    function addMinter(address minter) external onlyGuardian {
        if (minter == address(0)) revert Errors.ZeroAddress();
        minters[minter] = true;
        emit MinterAdded(minter);
    }

    /// @notice Revokes the minting right of `minter`
    /// @dev This has no effect on the ability of governors and guardians to mint
    function removeMinter(address minter) external onlyGuardian {
        minters[minter] = false;
        emit MinterRemoved(minter);
    }
}
