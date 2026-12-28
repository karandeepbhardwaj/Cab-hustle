// Runs inside Uber's or Lyft's own ride page and reports the fares on screen.
// It deliberately ignores class names, which change with every deploy, and works
// from what a person would see: a price, and the ride name it sits next to.
// It never reads form values.
(() => {
  const AMOUNT = String.raw`\d{1,4}(?:[.,]\d{2})?`;
  const PRICE = new RegExp(
    String.raw`^(?:(?:CA|C)?\s?\$\s?${AMOUNT}(?:\s?[-–—]\s?\$?\s?${AMOUNT})?|${AMOUNT}(?:\s?[-–—]\s?${AMOUNT})?\s?\$(?:\s?CA)?)$`, "i");
  const RIDE = /^(?:uber\s?x\b|uber\s?xl\b|uber\b|lyft\b|comfort\b|confort\b|extra comfort\b|black\b|premier\b|green\b|electric\b|pet\b|share\b|partag|wait\s?(?:&|and)\s?save|attend|priority\b|priorit|xl\b|standard\b|taxi\b|assist\b|wav\b)/i;

  const NOT_RIDE = /\$|\b(?:cash|one|pass|pink|credits?|cr[ée]dits?)\b/i;

  const clean = (s) => (s || "").replace(/[\u00a0\u202f\u2009]/g, " ").replace(/\s+/g, " ").trim();
  const visible = (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
  const parentOf = (el) => el.parentElement || (el.getRootNode() && el.getRootNode().host) || null;

  const elements = [];
  const collect = (root) => {
    for (const el of root.querySelectorAll("*")) {
      elements.push(el);
      if (el.shadowRoot) collect(el.shadowRoot);
    }
  };
  collect(document);

  const struck = (el) => {
    for (let node = el, i = 0; node && i < 4; node = parentOf(node), i++) {
      if (/^(S|DEL|STRIKE)$/.test(node.tagName)) return true;
      if (getComputedStyle(node).textDecorationLine.includes("line-through")) return true;
    }
    return Array.from(el.querySelectorAll("*")).some((child) =>
      /^(S|DEL|STRIKE)$/.test(child.tagName) ||
      getComputedStyle(child).textDecorationLine.includes("line-through"));
  };

  // The smallest elements whose whole text is a price, even if it is split across spans.
  const matches = elements.filter((el) => {
    if (/^(SCRIPT|STYLE|NOSCRIPT|OPTION)$/.test(el.tagName)) return false;
    const raw = el.textContent;
    return raw && raw.length < 60 && PRICE.test(clean(raw)) && visible(el);
  });
  const matched = new Set(matches);
  const prices = matches.filter((el) =>
    !Array.from(el.querySelectorAll("*")).some((child) => matched.has(child)) && !struck(el));

  const linesOf = (el) => (el.innerText || "").split("\n").map(clean).filter(Boolean);
  const rides = [];
  for (const price of prices) {
    let card = null;
    let name = null;
    for (let node = parentOf(price), i = 0; node && i < 12; node = parentOf(node), i++) {
      if (node === document.body || prices.some((p) => p !== price && node.contains(p))) break;
      card = node;
      name = linesOf(node).find((line) => line.length < 40 && RIDE.test(line) && !NOT_RIDE.test(line));
      if (name) break;
    }
    if (!card || !name) continue;
    const text = clean(card.innerText);
    const eta = text.match(/(\d{1,2})\s?min/i);
    rides.push({ name, price: clean(price.textContent), eta: eta ? Number(eta[1]) : null });
  }

  const pageText = clean(document.body ? document.body.innerText : "").slice(0, 6000);
  const has = (selector) => elements.some((el) => el.matches(selector) && visible(el));
  const here = location.hostname + location.pathname;
  const signInControl = elements.some((el) =>
    /^(A|BUTTON)$/.test(el.tagName) &&
    /^(log in|login|sign in|sign up|se connecter|connexion|s.inscrire)$/i.test(clean(el.textContent)) && visible(el));
  const signIn = rides.length === 0 && (
    /^(auth|accounts?|login)\./i.test(here) || /\/(login|signin|auth)(\/|$)/i.test(here) ||
    has('input[type="password"], input[type="tel"], input[autocomplete="one-time-code"]') || signInControl);

  return JSON.stringify({
    rides,
    signIn,
    challenge: rides.length === 0 &&
      (/verify (that )?you are (a )?human|unusual activity|are you a robot|êtes pas un robot/i.test(pageText) ||
       has('iframe[src*="captcha"], iframe[src*="arkose"]')),
    unavailable: rides.length === 0 &&
      /no (rides|cars) (are )?available|not available in (this|your) area|aucun(e)? (course|véhicule) disponible/i.test(pageText),
  });
})();
