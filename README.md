# Agri-Satellite-Verification

On-chain attestations for field boundaries and crop type verification via remote sensing technology.

## Overview

Agri-Satellite-Verification is a blockchain-based system that leverages remote sensing data to provide verifiable, on-chain attestations for agricultural field boundaries and crop classifications. This system enables trustless verification of agricultural data through a decentralized network of attestors.

## Problem Statement

Agricultural insurance, carbon credits, and subsidy programs require accurate verification of field boundaries and crop types. Traditional methods are costly, time-consuming, and prone to manipulation. Remote sensing technology combined with blockchain can provide transparent, immutable, and cost-effective verification.

## Solution

This project implements three core smart contracts that work together to create a decentralized verification system:

### 1. Field NFT Contract (`field-nft`)
- Issues unique NFT tokens for each registered agricultural field
- Stores geohash-encoded boundary metadata on-chain
- Tracks field ownership and transfer history
- Enables field identification and reference across the system

### 2. Remote Sensing Verifier (`rs-verifier`)
- Manages a registry of authorized attestors
- Records crop classification proofs submitted by attestors
- Links attestations to specific field NFTs
- Provides queryable verification records for third parties

### 3. Dispute Resolution Contract (`dispute-resolution`)
- Implements stake-based dispute mechanism
- Allows stakeholders to challenge false attestations
- Executes slashing of dishonest attestors' stakes
- Maintains system integrity through economic incentives

## Key Features

- **Decentralized Trust**: No single point of failure or control
- **Immutable Records**: All attestations permanently recorded on-chain
- **Economic Security**: Stake-based attestor system with slashing penalties
- **Geospatial Integration**: Geohash-based field boundary encoding
- **Dispute Mechanism**: Fair resolution process for contested attestations
- **Transparent Verification**: Public auditability of all claims and proofs

## Use Cases

1. **Agricultural Insurance**: Verify crop types and field conditions for claims processing
2. **Carbon Credits**: Validate land use changes and carbon sequestration practices
3. **Subsidy Programs**: Confirm eligibility criteria for agricultural subsidies
4. **Supply Chain**: Authenticate origin and farming practices for premium products
5. **Research**: Access verified agricultural data for climate and yield studies

## Architecture

```
┌─────────────────┐
│   Field NFT     │  ← Unique identifier per field
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  RS Verifier    │  ← Attestor registry + proofs
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│    Disputes     │  ← Challenge mechanism + slashing
└─────────────────┘
```

## Contract Interactions

- Field owners mint NFTs representing their agricultural plots
- Attestors stake tokens to join the verifier registry
- Remote sensing data is analyzed and submitted as attestations
- Third parties query verified crop classifications
- Disputes are raised and resolved through economic staking

## Technology Stack

- **Blockchain**: Stacks blockchain (Bitcoin-anchored)
- **Smart Contract Language**: Clarity
- **Remote Sensing**: Satellite imagery analysis (off-chain)
- **Geospatial Encoding**: Geohash standard

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
git clone <repository-url>
cd Agri-Satellite-Verification
npm install
```

### Testing

```bash
clarinet check
clarinet test
```

### Deployment

```bash
clarinet deploy
```

## Security Considerations

- Attestors must stake tokens, creating economic disincentive for fraud
- Dispute resolution includes time-locked challenge periods
- Geohash precision configurable based on use case requirements
- Contract upgrades require governance approval

## Future Enhancements

- Multi-signature attestations requiring consensus
- Time-series data for seasonal crop monitoring
- Integration with oracle networks for automated data feeds
- Cross-chain bridges for interoperability
- Governance token for protocol parameters

## Contributing

Contributions are welcome! Please follow standard Git workflow:
1. Fork the repository
2. Create a feature branch
3. Commit changes with clear messages
4. Submit a pull request

## License

MIT License

## Contact

For questions and support, please open an issue in the repository.

---

**Built with Clarity on Stacks**
