// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract StableCoin is ERC20 {
    event TokensMinted(address indexed to, uint256 amount);

    constructor() ERC20("Stable Coin", "STBL") {
        _mint(msg.sender, 1_000_000 * 10 ** decimals());
    }

    function decimals() public pure override returns (uint8) {
        return 1;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
        emit TokensMinted(to, amount);
    }
}

contract TokenStreamer {
    StableCoin public immutable token;

    error InvalidAmount();
    error StreamNotFound();
    error InvalidStreamDuration();
    error NotStreamRecipient();
    error StreamEnded();
    error InvalidRecipient();

    event StreamCreated(
        uint256 indexed streamId,
        address indexed sender,
        address indexed recipient,
        uint256 amount,
        uint256 duration
    );
    event StreamWithdrawal(uint256 indexed streamId, address indexed recipient, uint256 amount);
    event StreamDeposit(uint256 indexed streamId, address indexed sender, uint256 amount);

    struct Stream {
        address recipient;
        uint256 totalDeposited;
        uint256 totalWithdrawn;
        uint256 startTime;
        uint256 endTime;
        bool exists;
    }

    uint256 private nextStreamId = 1;
    mapping(uint256 => Stream) private streams;
    mapping(address => uint256[]) private userStreams;

    constructor(StableCoin stablecoin) {
        token = stablecoin;
    }

    function createStream(address recipient, uint256 amount, uint256 duration)
        external
        returns (uint256)
    {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();
        if (duration < 1 hours || duration > 365 days) {
            revert InvalidStreamDuration();
        }

        require(token.transferFrom(msg.sender, address(this), amount), "Transfer failed");

        uint256 streamId = nextStreamId;
        nextStreamId++;

        streams[streamId] = Stream({
            recipient: recipient,
            totalDeposited: amount,
            totalWithdrawn: 0,
            startTime: block.timestamp,
            endTime: block.timestamp + duration,
            exists: true
        });
        userStreams[recipient].push(streamId);

        emit StreamCreated(streamId, msg.sender, recipient, amount, duration);
        return streamId;
    }

    function withdrawFromStream(uint256 streamId) external {
        Stream storage stream = streams[streamId];
        if (!stream.exists) revert StreamNotFound();
        if (msg.sender != stream.recipient) revert NotStreamRecipient();

        uint256 available = getAvailableTokens(streamId);
        require(available > 0, "No tokens available");

        stream.totalWithdrawn += available;

        require(token.transfer(stream.recipient, available), "Transfer failed");
        emit StreamWithdrawal(streamId, stream.recipient, available);
    }

    function addToStream(uint256 streamId, uint256 amount) external {
        Stream storage stream = streams[streamId];
        if (!stream.exists) revert StreamNotFound();
        if (block.timestamp > stream.endTime) revert StreamEnded();
        if (amount == 0) revert InvalidAmount();

        require(token.transferFrom(msg.sender, address(this), amount), "Transfer failed");

        stream.totalDeposited += amount;
        emit StreamDeposit(streamId, msg.sender, amount);
    }

    function getStreamInfo(uint256 streamId)
        external
        view
        returns (
            address recipient,
            uint256 totalDeposited,
            uint256 totalWithdrawn,
            uint256 startTime,
            uint256 endTime,
            bool exists
        )
    {
        Stream memory stream = streams[streamId];
        return (
            stream.recipient,
            stream.totalDeposited,
            stream.totalWithdrawn,
            stream.startTime,
            stream.endTime,
            stream.exists
        );
    }

    function getStreamRate(uint256 streamId) public view returns (uint256) {
        Stream memory stream = streams[streamId];
        if (!stream.exists) return 0;

        uint256 duration = stream.endTime - stream.startTime;
        return stream.totalDeposited / duration;
    }

    function getAvailableTokens(uint256 streamId) public view returns (uint256) {
        Stream memory stream = streams[streamId];
        if (!stream.exists) return 0;

        uint256 elapsed;
        if (block.timestamp >= stream.endTime) {
            elapsed = stream.endTime - stream.startTime;
        } else {
            elapsed = block.timestamp - stream.startTime;
        }

        uint256 duration = stream.endTime - stream.startTime;
        uint256 vested = (stream.totalDeposited * elapsed) / duration;

        if (vested <= stream.totalWithdrawn) return 0;
        return vested - stream.totalWithdrawn;
    }

    function getUserStreams(address user) external view returns (uint256[] memory) {
        return userStreams[user];
    }
}
