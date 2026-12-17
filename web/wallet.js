window.avmWallet = {
  get available() {
    return typeof window.ethereum?.request === 'function';
  },
  async ensureChain(id, name, rpc, decimals) {
    const wallet = window.ethereum;
    if ((await wallet.request({ method: 'eth_chainId' })).toLowerCase() === id) return;
    try {
      await wallet.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: id }] });
    } catch (error) {
      if (error.code !== 4902) throw error;
      await wallet.request({
        method: 'wallet_addEthereumChain',
        params: [{
          chainId: id, chainName: name, rpcUrls: [rpc],
          nativeCurrency: { name: 'AVM', symbol: 'AVM', decimals },
        }],
      });
      if ((await wallet.request({ method: 'eth_chainId' })).toLowerCase() !== id)
        await wallet.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: id }] });
    }
    if ((await wallet.request({ method: 'eth_chainId' })).toLowerCase() !== id)
      throw new Error('Select the AVM network in your wallet.');
  },
  async connect(id, name, rpc, decimals) {
    const [address] = await window.ethereum.request({ method: 'eth_requestAccounts' });
    if (!address) throw new Error('Select a wallet account.');
    await this.ensureChain(id, name, rpc, decimals);
    return address;
  },
  async sign(message, address) {
    const bytes = Array.from(new TextEncoder().encode(message), b => b.toString(16).padStart(2, '0'));
    return window.ethereum.request({ method: 'personal_sign', params: ['0x' + bytes.join(''), address] });
  },
  async send(id, name, rpc, decimals, from, to, value, data) {
    await this.ensureChain(id, name, rpc, decimals);
    const [account] = await window.ethereum.request({ method: 'eth_accounts' });
    if (account?.toLowerCase() !== from) throw new Error('Select the wallet account shown in your order.');
    return window.ethereum.request({
      method: 'eth_sendTransaction', params: [{ from, to, value, data, chainId: id }],
    });
  },
  saveCsv(contents, name) {
    const url = URL.createObjectURL(new Blob([contents], { type: 'text/csv;charset=utf-8' }));
    const link = Object.assign(document.createElement('a'), { href: url, download: name });
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  },
};
