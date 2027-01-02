// Load on signed-in pages so signing out anywhere clears this origin's Folio drafts.
(() => {
  const prefix = 'folio.draft.';
  const fence = 'folio.signout';
  const day = 86400000;
  const logout = document.querySelector('form[action="/logout"]');
  const keys = () => Object.keys(localStorage).filter(key => key.startsWith(prefix));
  const id = () => Array.from(crypto.getRandomValues(new Uint8Array(16)),
    byte => byte.toString(16).padStart(2, '0')).join('');
  let epoch;
  try {
    epoch = localStorage.getItem(fence);
    for (const key of keys()) {
      let item;
      try { item = JSON.parse(localStorage.getItem(key)); } catch {}
      if (!item || item.epoch !== epoch || !(item.time > Date.now() - day)) localStorage.removeItem(key);
    }
  } catch {}

  logout?.addEventListener('submit', event => {
    try {
      if (keys().length && !confirm('Sign out and discard all local Folio recovery copies on this device?')) {
        event.preventDefault();
        return;
      }
      for (const key of keys()) localStorage.removeItem(key);
      localStorage.setItem(fence, id());
      window.dispatchEvent(new Event('folio:signout'));
      for (const key of keys()) localStorage.removeItem(key);
    } catch {
      alert('Could not clear local copies. Clear site data on this device after signing out.');
    }
  });

  window.folioDrafts = (form, recover) => {
    const keep = document.querySelector('#keep');
    const message = document.querySelector('#local-status');
    function notify(text) {
      if (message.textContent !== text) message.textContent = text;
    }
    const list = document.querySelector('#recover');
    const {writer, book, slug} = form.dataset;
    const group = prefix + JSON.stringify([writer, book]) + '.';
    const slot = group + id();
    let original;
    let latest;
    let attempt = id();
    let locked = false;
    document.querySelector('#local').hidden = false;

    function available() {
      if (epoch === undefined || epoch !== localStorage.getItem(fence)) {
        localStorage.removeItem(slot);
        throw new Error();
      }
    }

    function forget() {
      try {
        localStorage.removeItem(slot);
        if (original && localStorage.getItem(original.key) === original.raw) {
          localStorage.removeItem(original.key);
        }
        original = null;
        notify('');
      } catch { notify('Could not remove the local copy. Clear site data.'); }
    }

    function record(text, uncertain, sending = false) {
      latest = {text, uncertain};
      if (!keep.checked) return;
      try {
        available();
        const copy = {epoch, time: Date.now(), slug: form.dataset.slug, attempt, text, uncertain};
        localStorage.setItem(slot, JSON.stringify(copy));
        available();
        if (original && localStorage.getItem(original.key) === original.raw) {
          localStorage.removeItem(original.key);
          original = null;
        }
        notify(uncertain && !sending ? 'Local copy · Save unconfirmed' : 'Local copy kept');
      } catch { notify('Could not keep the latest local copy. Copy your text before leaving.'); }
    }

    keep.addEventListener('change', () => {
      if (!keep.checked) forget();
      else if (latest) record(latest.text, latest.uncertain);
    });

    function offer(key) {
      const raw = localStorage.getItem(key);
      const copy = JSON.parse(raw);
      if (copy?.slug !== slug || copy.epoch !== epoch || !copy.text ||
          !['title', 'tags', 'body'].every(k => typeof copy.text[k] === 'string') ||
          !/^[0-9a-f]{32}$/.test(copy.attempt)) return;
      const row = document.createElement('details');
      function add(tag, text) {
        const node = document.createElement(tag);
        node.textContent = text;
        row.append(node);
        return node;
      }
      const summary = add('summary', (copy.uncertain ? 'Save unconfirmed' : 'Local draft') + ' · ' +
        new Date(copy.time).toLocaleString());
      summary.id = 'copy-' + id();
      add('p', [copy.text.title, copy.text.tags].filter(Boolean).join(' · '));
      add('pre', copy.text.body).tabIndex = 0;
      function current() {
        try {
          available();
          if (copy.time > Date.now() - day && localStorage.getItem(key) === raw) return true;
        } catch {}
        notify('Local copy changed or expired. Reopen the editor.');
        return false;
      }
      const use = add('button', 'Review draft');
      use.setAttribute('aria-describedby', summary.id);
      use.onclick = () => {
        if (!current() || locked) return;
        attempt = copy.attempt;
        original = {key, raw};
        keep.checked = true;
        recover(copy.text, copy.uncertain);
        latest = {text: copy.text, uncertain: copy.uncertain};
        notify(copy.uncertain ? 'Local copy · Save unconfirmed' : 'Local copy kept');
      };
      const discard = add('button', 'Discard copy');
      discard.setAttribute('aria-describedby', summary.id);
      discard.onclick = () => {
        if (!current() || !confirm('Discard this local recovery copy?')) return;
        localStorage.removeItem(key);
        row.remove();
        const next = list.querySelector('summary');
        (next || form.elements.title).focus();
        if (!next) list.hidden = true;
      };
      list.append(row);
      list.hidden = false;
    }

    try {
      available();
      if (!document.querySelector('#message')) for (const key of keys()) if (key.startsWith(group)) offer(key);
    } catch { notify('Device storage unavailable.'); }

    function lock() {
      locked = true;
      list.hidden = true;
      list.replaceChildren();
    }
    function stop() {
      lock();
      keep.checked = false;
      keep.disabled = true;
      notify('Local recovery stopped.');
      try { localStorage.removeItem(slot); } catch {}
    }
    window.addEventListener('folio:signout', stop);
    window.addEventListener('storage', event => {
      if (event.key === fence || event.key === null) stop();
    });
    return {
      attempt: () => attempt, lock, record,
      saved() { latest = null; forget(); },
    };
  };
})();
