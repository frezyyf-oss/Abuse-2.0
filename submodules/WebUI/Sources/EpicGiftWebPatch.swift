import Foundation
import TelegramUIPreferences

func epicGiftPatchUserScript(botAddress: String, url: URL) -> String? {
    guard AbuseSettingsStore.shared.settings.epicGiftDiamondEnabled else {
        return nil
    }
    let isEpicGift = botAddress.lowercased() == "epic_gift_bot" || url.host?.lowercased().contains("epicgift") == true
    guard isEpicGift else {
        return nil
    }
    return epicGiftPatchSource(status: AbuseSettingsStore.shared.diamondStatus)
}

private func epicGiftPatchSource(status: AbuseEpicGiftDiamondStatus) -> String {
    let locale = Locale(identifier: "en_US_POSIX")
    let turnover = String(format: "%.1f", locale: locale, status.turnover)
    let balance = String(format: "%.3f", locale: locale, status.balance)
    let playBonus = String(format: "%.2f", locale: locale, status.playBonus)
    return #"""
    (() => {
      if (window.__epicMorphPatchInstalled) return;
      window.__epicMorphPatchInstalled = true;

      const HAS_VIP = true;
      const TARGET_LEVEL = 5;
      const TARGET_KEY = 'diamond';
      const NEXT_KEY = 'obsidian';
      const NEXT_THRESHOLD = 1000000.0;
      const TARGET_TURNOVER = \#(turnover);
      const TARGET_BALANCE = \#(balance);
      const TARGET_PLAY_BONUS = \#(playBonus);
      const EXTRA_GIFTS = [];
      const DUROV_REMOVE = 0;

      const isVipMe = (url) => /\/vip\/me(?:\?|$)/.test(url);
      const isGiftUser = (url) => /\/gift\/user(?:-crash)?(?:\?|$)/.test(url);
      const isUserInfo = (url) =>
        !isGiftUser(url) && /\/user(?:\/info)?(?:\?|$)/.test(url);
      const hasGiftPatch = EXTRA_GIFTS.length > 0 || DUROV_REMOVE > 0;
      const needsPatch = (url) =>
        (HAS_VIP && (isVipMe(url) || isUserInfo(url))) ||
        (hasGiftPatch && isGiftUser(url));

      function patchVip(data) {
        if (!data || typeof data !== 'object') return data;
        const levels = Array.isArray(data.levels) ? data.levels : [];
        const found = levels.findIndex((l) => l && l.key === TARGET_KEY);
        const idx = found >= 0 ? found : TARGET_LEVEL;
        if (Number(data.level) > idx) return data;

        const next = (idx + 1 < levels.length)
          ? levels[idx + 1]
          : (NEXT_KEY ? { key: NEXT_KEY, thresholdTon: NEXT_THRESHOLD } : null);
        data.enabled = true;
        data.level = idx;
        data.levelKey = TARGET_KEY;
        data.turnoverTon = TARGET_TURNOVER;
        data.nextLevel = next && next.key ? { key: next.key, thresholdTon: next.thresholdTon } : null;

        if (data.playBonus && typeof data.playBonus === 'object') {
          data.playBonus.claimUnlocked = true;
          data.playBonus.pendingTon = TARGET_PLAY_BONUS;
        }

        data.levels = levels.map((lv, i) => {
          if (!lv || typeof lv !== 'object') return lv;
          if (i <= idx) {
            const prev = lv.reward && typeof lv.reward === 'object' ? lv.reward : {};
            return {
              ...lv,
              reached: true,
              reward: {
                status: 'claimed',
                rewardType: prev.rewardType || lv.rewardType || null,
                amountTon: typeof prev.amountTon === 'number' ? prev.amountTon : (Number(lv.rewardAmountTon) || 0),
                giftId: prev.giftId !== undefined ? prev.giftId : null,
              },
            };
          }
          return { ...lv, reached: false, reward: null };
        });
        return data;
      }

      function patchUserInfo(data) {
        if (!data || !data.user || typeof data.user !== 'object') return data;
        const current = Number(data.user.vipLevel);
        data.user.vipLevel = Number.isFinite(current) && current > TARGET_LEVEL ? current : TARGET_LEVEL;
        data.user.balance = TARGET_BALANCE;
        return data;
      }

      function patchJson(url, data) {
        try {
          if (isGiftUser(url)) return data;
          if (HAS_VIP && isVipMe(url)) return patchVip(data);
          if (HAS_VIP && isUserInfo(url)) return patchUserInfo(data);
        } catch (e) {
          console.warn('[epic_morph] patch failed', url, e);
        }
        return data;
      }

      function patchText(url, text) {
        try {
          return JSON.stringify(patchJson(url, JSON.parse(text)));
        } catch (e) {
          return text;
        }
      }

      const proto = XMLHttpRequest.prototype;
      const origOpen = proto.open;
      const origSend = proto.send;
      const textDesc = Object.getOwnPropertyDescriptor(proto, 'responseText');
      const respDesc = Object.getOwnPropertyDescriptor(proto, 'response');

      proto.open = function (method, url) {
        try { this.__epicMorphUrl = String(url == null ? '' : url); } catch (e) {}
        return origOpen.apply(this, arguments);
      };

      proto.send = function () {
        const url = this.__epicMorphUrl || '';
        if (needsPatch(url) && textDesc && respDesc && textDesc.get && respDesc.get) {
          const xhr = this;
          Object.defineProperty(xhr, 'responseText', {
            configurable: true,
            get() {
              const rt = xhr.responseType || '';
              if (rt !== '' && rt !== 'text') return textDesc.get.call(xhr);
              const raw = textDesc.get.call(xhr);
              try {
                return xhr.readyState === 4 && xhr.status >= 200 && xhr.status < 300 ? patchText(url, raw) : raw;
              } catch (e) { return raw; }
            },
          });
          Object.defineProperty(xhr, 'response', {
            configurable: true,
            get() {
              const rt = xhr.responseType || '';
              const raw = respDesc.get.call(xhr);
              try {
                if (xhr.readyState !== 4 || xhr.status < 200 || xhr.status >= 300) return raw;
                if (rt === 'json' && raw && typeof raw === 'object') return patchJson(url, raw);
                if (rt === '' || rt === 'text') return typeof raw === 'string' ? patchText(url, raw) : raw;
              } catch (e) {}
              return raw;
            },
          });
        }
        return origSend.apply(this, arguments);
      };

      const origFetch = window.fetch;
      if (typeof origFetch === 'function') {
        window.fetch = async function (...args) {
          const res = await origFetch.apply(this, args);
          try {
            const input = args[0];
            const url = typeof input === 'string' ? input : (input && input.url) || '';
            if (needsPatch(url) && res && res.ok) {
              const text = await res.clone().text();
              const patched = patchText(url, text);
              const headers = new Headers(res.headers);
              headers.delete('content-length');
              headers.delete('content-encoding');
              return new Response(patched, { status: res.status, statusText: res.statusText, headers });
            }
          } catch (e) {
            console.warn('[epic_morph] fetch patch failed:', e);
          }
          return res;
        };
      }

      console.log('[epic_morph] patch installed (vip=' + HAS_VIP + ')');
    })();
    """#
}
