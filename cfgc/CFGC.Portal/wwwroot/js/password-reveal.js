// Show / hide the text in password fields: any button with class "acc-reveal" toggles the input next to it.
// Uses event delegation, so it works however the page was loaded.
document.addEventListener('click', function (e) {
    var button = e.target.closest('.acc-reveal');
    if (!button) return;
    var input = button.parentElement.querySelector('input');
    if (!input) return;
    var show = input.type === 'password';
    input.type = show ? 'text' : 'password';
    button.setAttribute('aria-pressed', show ? 'true' : 'false');
    button.setAttribute('aria-label', show ? 'Hide password' : 'Show password');
    button.classList.toggle('acc-reveal-on', show);
    input.focus();
});
