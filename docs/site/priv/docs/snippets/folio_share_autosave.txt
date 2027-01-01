const form = document.querySelector('#body').form;
const base = form.dataset.base;
const button = form.querySelector('[type="submit"]');
const status = document.querySelector('#save-status');

if (button && status) {
  let timer;
  let due;
  let pending = false;
  let saving = false;
  let composing = false;
  let paused = false;

  function warn(event) {
    event.preventDefault();
    event.returnValue = true;
  }

  function announce(text) {
    if (status.textContent !== text) status.textContent = text;
  }

  function schedule() {
    clearTimeout(timer);
    if (paused || saving || !pending) return;
    if (composing) {
      announce('Unsaved changes');
      return;
    }
    if (!form.elements.title.value.trim()) {
      announce('Add a title to save');
      return;
    }
    announce('Unsaved changes');
    timer = setTimeout(save, Math.max(0, due - performance.now()));
  }

  function changed() {
    window.addEventListener('beforeunload', warn);
    pending = true;
    due = performance.now() + 2000;
    schedule();
  }

  function clearErrors() {
    document.querySelector('#message')?.remove();
    for (const field of form.querySelectorAll('[aria-invalid]')) {
      field.removeAttribute('aria-invalid');
      const ids = (field.getAttribute('aria-describedby') || '').replace(/message|save-status/g, '').trim();
      if (ids) field.setAttribute('aria-describedby', ids);
      else field.removeAttribute('aria-describedby');
    }
  }

  function pause(message) {
    clearTimeout(timer);
    paused = true;
    button.setAttribute('aria-disabled', 'true');
    announce(message);
  }

  async function save(manual = false) {
    if (paused || saving || composing || (!manual && !pending)) return;
    clearTimeout(timer);
    saving = true;
    pending = false;
    button.setAttribute('aria-disabled', 'true');
    announce('Saving…');
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 10000);
    try {
      const fields = new URLSearchParams(new FormData(form));
      fields.set('autosave', 'yes');
      const response = await fetch(form.action, {
        method: 'POST',
        body: fields,
        redirect: 'error',
        signal: controller.signal,
      });
      if (paused) return;
      if (response.status === 403) {
        pause('Save refused. Copy your draft and sign in again.');
        return;
      }
      if (response.status === 404) {
        pause('Note unavailable. Copy your draft before reopening the notebook.');
        return;
      }
      const result = await response.json();
      if (paused) return;
      if (response.status === 422) {
        if (!pending) {
          clearErrors();
          announce(result.message);
          const field = document.getElementById(result.field);
          if (field) {
            field.setAttribute('aria-invalid', 'true');
            const ids = field.getAttribute('aria-describedby') || '';
            if (!ids.includes('save-status')) {
              field.setAttribute('aria-describedby', (ids + ' save-status').trim());
            }
            if (manual && field.offsetWidth) field.focus();
          }
        }
        return;
      }
      if (response.status === 409) {
        pause('Note changed elsewhere. Copy this draft before reopening the note.');
        return;
      }
      if (!response.ok || !/^[a-z0-9]+$/.test(result.slug ?? '') || !result.revision) {
        throw new Error();
      }
      // Keep the live fields and selection. Advance only the saved identity.
      form.elements.revision.value = result.revision;
      if (form.getAttribute('action') === base + '/new') {
        const edit = base + '/notes/' + result.slug + '/edit';
        form.action = edit;
        history.replaceState(null, '', edit);
        form.querySelector('h1').textContent = 'Edit note';
        document.title = 'Edit note · Folio';
      }
      clearErrors();
      if (!pending) {
        window.removeEventListener('beforeunload', warn);
        announce('Saved');
        if (manual) {
          form.inert = true;
          location.assign(base + '/notes/' + result.slug);
        }
      }
    } catch {
      if (paused) return;
      // Even a timed-out create may already have committed. Never replay it.
      pause('Save unconfirmed. Copy this draft and check the notebook.');
    } finally {
      clearTimeout(timeout);
      saving = false;
      if (!paused) button.removeAttribute('aria-disabled');
      schedule();
    }
  }

  window.addEventListener('pageshow', () => { form.inert = false; });
  form.addEventListener('compositionstart', () => {
    composing = true;
    clearTimeout(timer);
  });
  form.addEventListener('compositionend', () => {
    composing = false;
    due = performance.now() + 2000;
    schedule();
  });
  form.addEventListener('input', changed);
  form.addEventListener('submit', event => {
    event.preventDefault();
    save(true);
  });
  status.textContent = 'Autosave after 2s';
  for (const root of document.querySelectorAll('[data-zev-live]')) {
    function checkAccess() {
      if (root.dataset.zevState !== 'ended') return;
      document.querySelector('.people').hidden = true;
      pause('Saving stopped. Copy your draft and check the notebook.');
    }
    root.addEventListener('zev:ended', checkAccess);
    checkAccess();
  }
}
