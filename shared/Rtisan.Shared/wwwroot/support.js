// Help & support: the message editor (formatting, pasted and uploaded pictures) and the screenshot of the page.
// Pictures go to the server as they are added (SupportUploader.UploadImage) and show at once from the browser's own
// copy; the saved HTML points at the server's address (/support-file/...), kept in data-src until then.

export function init(el, uploader) {
    el.addEventListener('paste', async e => {
        const files = [...(e.clipboardData?.items || [])].filter(i => i.kind === 'file' && i.type.startsWith('image/')).map(i => i.getAsFile());
        if (files.length) { e.preventDefault(); for (const f of files) await addImage(el, uploader, f); }
    });
    el.addEventListener('dragover', e => e.preventDefault());
    el.addEventListener('drop', async e => {
        const files = [...(e.dataTransfer?.files || [])].filter(f => f.type.startsWith('image/'));
        if (files.length) { e.preventDefault(); for (const f of files) await addImage(el, uploader, f); }
    });
}

async function addImage(el, uploader, blob) {
    let url = null;
    try { url = await uploader.invokeMethodAsync('UploadImage', DotNet.createJSStreamReference(blob), blob.type); }
    catch { alert('That picture could not be added. Pictures can be PNG, JPEG, GIF or WebP, up to 10 MB.'); return; }
    if (!url) return;
    const img = document.createElement('img');
    img.src = URL.createObjectURL(blob);
    img.dataset.src = url;
    img.alt = 'Picture';
    insertAtCaret(el, img);
}

function insertAtCaret(el, node) {
    el.focus();
    const sel = window.getSelection();
    if (sel && sel.rangeCount && el.contains(sel.getRangeAt(0).commonAncestorContainer)) {
        const range = sel.getRangeAt(0);
        range.deleteContents();
        range.insertNode(node);
        range.setStartAfter(node); range.collapse(true);
        sel.removeAllRanges(); sel.addRange(range);
    } else {
        el.appendChild(node);
    }
    el.appendChild(document.createElement('br'));
}

export function pickImage(el, uploader, input) {
    input.onchange = async () => { for (const f of input.files) await addImage(el, uploader, f); input.value = ''; };
    input.click();
}

export function format(el, command) { el.focus(); document.execCommand(command, false, null); }

export function getHtml(el) {
    const copy = el.cloneNode(true);
    copy.querySelectorAll('img').forEach(i => { if (i.dataset.src) { i.setAttribute('src', i.dataset.src); i.removeAttribute('data-src'); } });
    return copy.innerHTML;
}

export function setHtml(el, html) { el.innerHTML = html || ''; }

// A picture already on the server (the screenshot), with a caption above it. blankLines empty lines go first, with the
// cursor on the first, so the person can see where to start typing.
export function insertUploaded(el, objectUrl, serverUrl, caption, blankLines) {
    const first = el.firstChild;
    for (let i = 0; i < (blankLines || 0); i++) {
        const p = document.createElement('p'); p.appendChild(document.createElement('br')); el.insertBefore(p, first);
    }
    if (caption) { const p = document.createElement('p'); p.textContent = caption; el.appendChild(p); }
    const img = document.createElement('img');
    img.src = objectUrl; img.dataset.src = serverUrl; img.alt = 'Screenshot';
    el.appendChild(img);
    el.appendChild(document.createElement('p'));
    if (blankLines) {
        el.focus();
        const r = document.createRange(); r.setStart(el.firstChild, 0); r.collapse(true);
        const s = window.getSelection(); s.removeAllRanges(); s.addRange(r);
    }
}

// The screen the person is on, as a picture: drawn in the browser by html-to-image (loaded once, when first needed).
// Returns { objectUrl, serverUrl } or null when it cannot be made (e.g. no internet for the library).
export async function captureScreen(uploader) {
    try {
        if (!window.htmlToImage) await loadScript('https://cdn.jsdelivr.net/npm/html-to-image@1.11.11/dist/html-to-image.js');
        const blob = await window.htmlToImage.toBlob(document.body, {
            pixelRatio: 1, skipFonts: true, backgroundColor: '#ffffff',
            filter: n => !(n.classList && (n.classList.contains('mud-overlay') || n.classList.contains('mud-popover')))
        });
        if (!blob) return null;
        const serverUrl = await uploader.invokeMethodAsync('UploadImage', DotNet.createJSStreamReference(blob), blob.type || 'image/png');
        return serverUrl ? { objectUrl: URL.createObjectURL(blob), serverUrl } : null;
    } catch { return null; }
}

function loadScript(src) {
    return new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = src; s.onload = resolve; s.onerror = reject;
        document.head.appendChild(s);
    });
}

export function pageUrl() { return location.pathname + location.search; }
