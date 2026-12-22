// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.17;

import { Distributor, MerkleTree } from "../../contracts/Distributor.sol";
import { CampaignParameters } from "../../contracts/struct/CampaignParameters.sol";
import { IAccessControlManager } from "../../contracts/interfaces/IAccessControlManager.sol";
import { GatedMockToken } from "../../contracts/mock/GatedMockToken.sol";
import { Errors } from "../../contracts/utils/Errors.sol";
import { Fixture } from "../Fixture.t.sol";

contract GatedMockTokenTest is Fixture {
    GatedMockToken public token;
    Distributor public distributor;

    event MinterAdded(address indexed minter);
    event MinterRemoved(address indexed minter);

    function setUp() public override {
        super.setUp();
        distributor = Distributor(deployUUPS(address(new Distributor()), hex""));
        distributor.initialize(IAccessControlManager(address(accessControlManager)));
        token = new GatedMockToken("merklTest", "merklTest", 6, address(distributor));

        address[] memory tokens = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        tokens[0] = address(token);
        amounts[0] = 1;
        vm.startPrank(governor);
        creator.setNewDistributor(address(distributor));
        creator.setRewardTokenMinAmounts(tokens, amounts);
        vm.stopPrank();
    }

    function _campaign() internal view returns (CampaignParameters memory) {
        return
            CampaignParameters({
                campaignId: bytes32(0),
                creator: address(0),
                campaignData: hex"ab",
                rewardToken: address(token),
                amount: 1e9,
                campaignType: 0,
                startTimestamp: uint32(block.timestamp + 1),
                duration: 3600
            });
    }

    function _fundAndApprove(address user) internal {
        vm.prank(guardian);
        token.mint(user, 1e10);
        vm.startPrank(user);
        token.approve(address(creator), type(uint256).max);
        creator.acceptConditions();
        vm.stopPrank();
    }

    function test_Constructor() public view {
        assertEq(token.name(), "merklTest");
        assertEq(token.symbol(), "merklTest");
        assertEq(token.decimals(), 6);
        assertEq(token.totalSupply(), 0);
        assertEq(address(token.accessControlManager()), address(accessControlManager));
    }

    function test_RevertWhen_DistributorNotInitialized() public {
        address uninitialized = deployUUPS(address(new Distributor()), hex"");
        vm.expectRevert(Errors.ZeroAddress.selector);
        new GatedMockToken("merklTest", "merklTest", 6, uninitialized);
    }

    function test_Mint_GuardianAndGovernor() public {
        vm.prank(guardian);
        token.mint(alice, 1);
        vm.prank(governor);
        token.mint(alice, 2);
        assertEq(token.balanceOf(alice), 3);
    }

    function test_RevertWhen_MintNotTrusted() public {
        // The deployer of the token has no specific right
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);

        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);
    }

    function test_Mint_FormerGuardian() public {
        accessControlManager.toggleGuardian(guardian);
        vm.prank(guardian);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(alice, 1);
    }

    function test_AddAndRemoveMinter() public {
        vm.expectEmit(true, false, false, true, address(token));
        emit MinterAdded(alice);
        vm.prank(guardian);
        token.addMinter(alice);
        assertTrue(token.minters(alice));

        vm.prank(alice);
        token.mint(bob, 1);
        assertEq(token.balanceOf(bob), 1);

        vm.expectEmit(true, false, false, true, address(token));
        emit MinterRemoved(alice);
        vm.prank(guardian);
        token.removeMinter(alice);
        assertFalse(token.minters(alice));

        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.mint(bob, 1);
    }

    function test_RevertWhen_MinterManagesMinters() public {
        vm.prank(guardian);
        token.addMinter(alice);

        vm.startPrank(alice);
        vm.expectRevert(Errors.NotGovernorOrGuardian.selector);
        token.addMinter(bob);
        vm.expectRevert(Errors.NotGovernorOrGuardian.selector);
        token.removeMinter(alice);
        vm.stopPrank();
    }

    function test_RevertWhen_AddMinterZeroAddress() public {
        vm.prank(guardian);
        vm.expectRevert(Errors.ZeroAddress.selector);
        token.addMinter(address(0));
    }

    function test_Burn() public {
        vm.prank(guardian);
        token.mint(alice, 3);
        vm.prank(alice);
        token.burn(1);
        assertEq(token.balanceOf(alice), 2);
        assertEq(token.totalSupply(), 2);
    }

    function test_CreateCampaign_MinterAndGuardian() public {
        _fundAndApprove(alice);
        vm.prank(guardian);
        token.addMinter(alice);
        vm.prank(alice);
        creator.createCampaign(_campaign());
        assertEq(token.balanceOf(address(distributor)), 9e8); // 10% fees

        _fundAndApprove(guardian);
        CampaignParameters memory campaign = _campaign();
        campaign.campaignData = hex"cd";
        vm.prank(guardian);
        creator.createCampaign(campaign);
        assertEq(token.balanceOf(address(distributor)), 18e8);
    }

    function test_RevertWhen_CreateCampaignNotMinter() public {
        _fundAndApprove(alice);
        CampaignParameters memory campaign = _campaign();
        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        creator.createCampaign(campaign);
    }

    function test_RevertWhen_CreateCampaignFormerMinter() public {
        _fundAndApprove(alice);
        vm.startPrank(guardian);
        token.addMinter(alice);
        token.removeMinter(alice);
        vm.stopPrank();
        CampaignParameters memory campaign = _campaign();
        vm.prank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        creator.createCampaign(campaign);
    }

    function test_RevertWhen_CreateCampaignFromPredepositedBalance() public {
        _fundAndApprove(alice);
        CampaignParameters memory campaign = _campaign();
        vm.startPrank(alice);
        creator.increaseTokenBalance(alice, address(token), 1e9);
        vm.expectRevert(Errors.NotTrusted.selector);
        creator.createCampaign(campaign);

        // Tokens are not stuck
        creator.decreaseTokenBalance(alice, address(token), alice, 1e9);
        vm.stopPrank();
        assertEq(token.balanceOf(alice), 1e10);
    }

    function test_RevertWhen_TransferToDistributorNotMinter() public {
        _fundAndApprove(alice);
        vm.startPrank(alice);
        vm.expectRevert(Errors.NotTrusted.selector);
        token.transfer(address(distributor), 1);

        // Other transfers are not restricted
        token.transfer(bob, 1);
        vm.stopPrank();
        assertEq(token.balanceOf(bob), 1);
    }

    function test_Claim_NotMinter() public {
        vm.prank(guardian);
        token.mint(address(distributor), 5);

        // Tree with a single leaf
        bytes32 root = keccak256(abi.encode(alice, address(token), 5));
        vm.prank(governor);
        distributor.updateTree(MerkleTree({ merkleRoot: root, ipfsHash: bytes32(0) }));
        vm.warp(distributor.endOfDisputePeriod() + 1);

        address[] memory users = new address[](1);
        address[] memory tokens = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        users[0] = alice;
        tokens[0] = address(token);
        amounts[0] = 5;
        vm.prank(alice);
        distributor.claim(users, tokens, amounts, new bytes32[][](1));
        assertEq(token.balanceOf(alice), 5);
    }
}
