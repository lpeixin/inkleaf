import Foundation

/// Generates the custom E-Ink CSS and JavaScript bridge injected into EPUB XHTML documents.
public enum ReaderInjectionScript {
    public struct Configuration: Equatable, Sendable {
        public let mode: ReadingMode
        public let fontFamilyCSS: String
        public let fontSizePx: Int
        public let prevChapterLabel: String
        public let nextChapterLabel: String
        public let hasPrevChapter: Bool
        public let hasNextChapter: Bool

        public init(
            mode: ReadingMode,
            fontFamilyCSS: String,
            fontSizePx: Int,
            prevChapterLabel: String,
            nextChapterLabel: String,
            hasPrevChapter: Bool,
            hasNextChapter: Bool
        ) {
            self.mode = mode
            self.fontFamilyCSS = fontFamilyCSS
            self.fontSizePx = fontSizePx
            self.prevChapterLabel = prevChapterLabel
            self.nextChapterLabel = nextChapterLabel
            self.hasPrevChapter = hasPrevChapter
            self.hasNextChapter = hasNextChapter
        }
    }

    /// Core bootstrap script injected once at document end (`WKUserScriptInjectionTime.atDocumentEnd`).
    public static let bootstrapJS: String = #"""
    (function() {
      if (window.__inkleafInitialized) return;
      window.__inkleafInitialized = true;

      const state = {
        configured: false,
        mode: 'paginated',
        fontFamily: '"Songti SC", Georgia, serif',
        fontSize: 18,
        currentPage: 0,
        totalPages: 1,
        pageWidth: window.innerWidth || 900,
        fraction: 0,
        hasPrevChapter: false,
        hasNextChapter: false,
        prevLabel: 'Previous Chapter',
        nextLabel: 'Next Chapter',
        scrollReportTimer: null,
        resizeTimer: null,
        relayoutTimer: null,
        observedImages: new WeakSet()
      };

      function post(payload) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.inkleaf) {
            window.webkit.messageHandlers.inkleaf.postMessage(payload);
          }
        } catch (e) {}
      }

      function ensureStyleElement() {
        let el = document.getElementById('__inkleaf_style');
        if (!el) {
          el = document.createElement('style');
          el.id = '__inkleaf_style';
          (document.head || document.documentElement).appendChild(el);
        }
        return el;
      }

      function dismissFootnotePopup() {
        const existing = document.getElementById('__inkleaf_footnote_popup');
        if (existing) existing.remove();
      }

      function showFootnotePopup(text) {
        dismissFootnotePopup();
        if (!text || !document.body) return;

        const overlay = document.createElement('div');
        overlay.id = '__inkleaf_footnote_popup';
        overlay.setAttribute('data-inkleaf-ui', '1');
        overlay.style.position = 'fixed';
        overlay.style.left = '0';
        overlay.style.right = '0';
        overlay.style.bottom = '58px';
        overlay.style.zIndex = '99999';
        overlay.style.display = 'flex';
        overlay.style.justifyContent = 'center';
        overlay.style.padding = '0 28px';
        overlay.style.pointerEvents = 'none';

        const card = document.createElement('div');
        card.style.pointerEvents = 'auto';
        card.style.maxWidth = '560px';
        card.style.width = '100%';
        card.style.background = '#F4F2EC';
        card.style.color = '#1A1A1A';
        card.style.border = '1px solid #1A1A1A';
        card.style.borderRadius = '6px';
        card.style.padding = '12px 14px';
        card.style.fontFamily = state.fontFamily;
        card.style.fontSize = Math.max(13, state.fontSize - 2) + 'px';
        card.style.lineHeight = '1.65';
        card.style.display = 'flex';
        card.style.alignItems = 'flex-start';
        card.style.gap = '12px';

        const bodySpan = document.createElement('div');
        bodySpan.textContent = text;
        bodySpan.style.flex = '1';

        const closeBtn = document.createElement('button');
        closeBtn.type = 'button';
        closeBtn.textContent = '×';
        closeBtn.style.fontFamily = 'Menlo, monospace';
        closeBtn.style.fontSize = '15px';
        closeBtn.style.lineHeight = '1';
        closeBtn.style.color = '#1A1A1A';
        closeBtn.style.background = 'transparent';
        closeBtn.style.border = '1px solid #D5D1C7';
        closeBtn.style.borderRadius = '4px';
        closeBtn.style.padding = '3px 7px';
        closeBtn.style.cursor = 'pointer';
        closeBtn.addEventListener('click', function(e) {
          e.stopPropagation();
          dismissFootnotePopup();
        });

        card.appendChild(bodySpan);
        card.appendChild(closeBtn);
        overlay.appendChild(card);
        document.documentElement.appendChild(overlay);
      }

      function markInlineImages() {
        const imgs = document.querySelectorAll('img');
        imgs.forEach(function(img) {
          const widthAttr = parseInt(img.getAttribute('width') || '0', 10);
          const heightAttr = parseInt(img.getAttribute('height') || '0', 10);
          const isFootnoteClass = img.classList && (
            img.classList.contains('epub-footnote') ||
            img.classList.contains('footnote') ||
            img.classList.contains('icon')
          );
          const insideNoteref = !!img.closest('a[epub\\:type="noteref"], a[role="doc-noteref"]');
          const smallAttr = (widthAttr > 0 && widthAttr <= 42) || (heightAttr > 0 && heightAttr <= 42);
          const smallNatural = img.complete && img.naturalWidth > 0 && img.naturalWidth <= 48 && img.naturalHeight <= 48;

          if (isFootnoteClass || insideNoteref || smallAttr || smallNatural) {
            img.setAttribute('data-inkleaf-inline', '1');
          }

          if (!state.observedImages.has(img)) {
            state.observedImages.add(img);
            if (!img.complete) {
              img.addEventListener('load', function() {
                if (img.naturalWidth > 0 && img.naturalWidth <= 48 && img.naturalHeight <= 48) {
                  img.setAttribute('data-inkleaf-inline', '1');
                }
                scheduleDynamicRelayout();
              }, { once: true });
              img.addEventListener('error', function() {
                scheduleDynamicRelayout();
              }, { once: true });
            }
          }
        });
      }

      function isSingleImageOnlyPage() {
        if (!document.body) return false;
        const blockImgs = Array.from(document.querySelectorAll('img')).filter(function(img) {
          return img.getAttribute('data-inkleaf-inline') !== '1';
        });
        if (blockImgs.length !== 1) return false;
        const textLen = (document.body.innerText || '').trim().length;
        return textLen <= 10;
      }

      function updateScrollChapterFooter() {
        let footer = document.getElementById('__inkleaf_scroll_footer');
        if (state.mode !== 'scroll') {
          if (footer) footer.remove();
          return;
        }
        if (!document.body) return;
        if (!footer) {
          footer = document.createElement('div');
          footer.id = '__inkleaf_scroll_footer';
          footer.setAttribute('data-inkleaf-ui', '1');
          document.body.appendChild(footer);
        }
        footer.innerHTML = '';
        footer.style.display = 'flex';
        footer.style.justifyContent = 'space-between';
        footer.style.alignItems = 'center';
        footer.style.gap = '12px';
        footer.style.marginTop = '56px';
        footer.style.paddingTop = '22px';
        footer.style.borderTop = '1px solid #D5D1C7';

        function makeBtn(label, action) {
          const btn = document.createElement('button');
          btn.type = 'button';
          btn.textContent = label;
          btn.style.fontFamily = 'Menlo, "PingFang SC", monospace';
          btn.style.fontSize = '12px';
          btn.style.letterSpacing = '0.04em';
          btn.style.color = '#1A1A1A';
          btn.style.background = '#F4F2EC';
          btn.style.border = '1px solid #1A1A1A';
          btn.style.borderRadius = '4px';
          btn.style.padding = '7px 14px';
          btn.style.cursor = 'pointer';
          btn.addEventListener('click', function(e) {
            e.stopPropagation();
            post({ type: action });
          });
          return btn;
        }

        const leftSlot = document.createElement('div');
        if (state.hasPrevChapter) {
          leftSlot.appendChild(makeBtn('← ' + state.prevLabel, 'prevChapter'));
        }
        const rightSlot = document.createElement('div');
        if (state.hasNextChapter) {
          rightSlot.appendChild(makeBtn(state.nextLabel + ' →', 'nextChapter'));
        }
        footer.appendChild(leftSlot);
        footer.appendChild(rightSlot);
      }

      function computeMargins(vw) {
        return Math.max(44, Math.min(116, Math.round(vw * 0.11)));
      }

      function applyStyles() {
        markInlineImages();
        const vw = Math.max(320, window.innerWidth || 900);
        const vh = Math.max(320, window.innerHeight || 700);
        state.pageWidth = vw;
        const marginX = computeMargins(vw);
        const colWidth = Math.max(220, vw - marginX * 2);
        const colGap = marginX * 2;
        const topPad = 68;
        const bottomPad = 64;
        const maxImgHeight = Math.max(180, vh - topPad - bottomPad - 36);
        const singleImagePage = isSingleImageOnlyPage();

        const baseCSS = `
          :root {
            color-scheme: light !important;
          }
          html {
            background-color: #F4F2EC !important;
            color: #1A1A1A !important;
            -webkit-font-smoothing: antialiased;
            text-rendering: optimizeLegibility;
          }
          body {
            background-color: #F4F2EC !important;
            color: #1A1A1A !important;
            font-family: ${state.fontFamily} !important;
            font-size: ${state.fontSize}px !important;
            line-height: 1.75 !important;
            word-wrap: break-word;
            overflow-wrap: break-word;
          }
          body * {
            background-color: transparent !important;
            color: inherit !important;
            font-family: inherit !important;
          }
          p, p *, li, li *, dd, dt, div, span, b, strong, em, i, u, blockquote, blockquote *, td, th {
            font-size: ${state.fontSize}px !important;
            line-height: 1.75 !important;
          }
          p {
            margin-top: 0.55em;
            margin-bottom: 0.75em;
            text-align: justify;
          }
          h1, h2, h3, h4, h5, h6 {
            color: #1A1A1A !important;
            line-height: 1.35 !important;
            margin-top: 1.15em;
            margin-bottom: 0.55em;
            break-after: avoid;
            page-break-after: avoid;
          }
          h1, h1 * { font-size: ${Math.round(state.fontSize * 1.55)}px !important; line-height: 1.35 !important; }
          h2, h2 * { font-size: ${Math.round(state.fontSize * 1.32)}px !important; line-height: 1.35 !important; }
          h3, h3 * { font-size: ${Math.round(state.fontSize * 1.15)}px !important; line-height: 1.38 !important; }
          h4, h4 *, h5, h5 *, h6, h6 * { font-size: ${Math.round(state.fontSize * 1.06)}px !important; line-height: 1.4 !important; }
          sub, sup {
            font-size: 0.75em !important;
            line-height: 0 !important;
          }
          a {
            color: #1A1A1A !important;
            text-decoration: underline;
            text-decoration-color: #6E6B64;
            text-underline-offset: 3px;
          }
          a[epub\\:type="noteref"], a[role="doc-noteref"] {
            text-decoration: none !important;
          }
          blockquote {
            border-left: 2px solid #1A1A1A !important;
            padding-left: 1em !important;
            margin-left: 0.25em !important;
            color: #44423D !important;
          }
          pre, code, pre *, code * {
            font-family: Menlo, "SF Mono", "PingFang SC", monospace !important;
            font-size: ${Math.max(12, state.fontSize - 2)}px !important;
            line-height: 1.55 !important;
          }
          pre {
            border: 1px solid #D5D1C7 !important;
            padding: 10px 12px !important;
            border-radius: 4px !important;
            white-space: pre-wrap !important;
            overflow-x: auto !important;
          }
          hr {
            border: none !important;
            border-top: 1px solid #D5D1C7 !important;
            margin: 1.5em 0 !important;
          }
          img, svg, figure, table {
            max-width: 100% !important;
            height: auto !important;
            break-inside: avoid;
            page-break-inside: avoid;
          }
          img:not([data-inkleaf-inline="1"]) {
            display: block;
            margin: ${singleImagePage ? '0 auto' : '0.85em auto'};
            max-height: ${maxImgHeight}px !important;
            object-fit: contain;
          }
          img[data-inkleaf-inline="1"], a img.epub-footnote {
            display: inline-block !important;
            margin: 0 2px !important;
            vertical-align: middle !important;
            max-height: 1.15em !important;
            width: auto !important;
          }
          table {
            border-collapse: collapse !important;
            width: 100% !important;
            margin: 1em 0 !important;
          }
          th, td {
            border: 1px solid #D5D1C7 !important;
            padding: 6px 8px !important;
          }
        `;

        let modeCSS = '';
        if (state.mode === 'paginated') {
          modeCSS = `
            html {
              margin: 0 !important;
              padding: 0 !important;
              width: ${vw}px !important;
              height: ${vh}px !important;
              overflow: hidden !important;
            }
            body {
              margin: 0 !important;
              padding: ${topPad}px ${marginX}px ${bottomPad}px ${marginX}px !important;
              box-sizing: border-box !important;
              width: ${vw}px !important;
              height: ${vh}px !important;
              column-width: ${colWidth}px !important;
              -webkit-column-width: ${colWidth}px !important;
              column-gap: ${colGap}px !important;
              -webkit-column-gap: ${colGap}px !important;
              column-fill: auto !important;
              overflow: visible !important;
              transition: none !important;
            }
          `;
        } else {
          modeCSS = `
            html {
              margin: 0 !important;
              padding: 0 !important;
              width: 100% !important;
              height: auto !important;
              overflow-x: hidden !important;
              overflow-y: auto !important;
            }
            body {
              max-width: 720px !important;
              margin: 0 auto !important;
              padding: 72px 40px 92px 40px !important;
              box-sizing: border-box !important;
              width: auto !important;
              height: auto !important;
              column-width: auto !important;
              -webkit-column-width: auto !important;
              column-count: auto !important;
              transform: none !important;
            }
          `;
        }

        ensureStyleElement().textContent = baseCSS + modeCSS;
        updateScrollChapterFooter();

        if (state.mode === 'paginated') {
          window.scrollTo(0, 0);
        }
      }

      function measureTotalPages() {
        if (!document.body || state.mode !== 'paginated') {
          state.totalPages = 1;
          return 1;
        }
        const vw = state.pageWidth;
        const marginX = computeMargins(vw);
        const prevTransform = document.body.style.transform;
        document.body.style.transform = 'translateX(0px)';
        // Force synchronous style/layout flush
        void document.body.offsetWidth;

        const scrollW = document.body.scrollWidth;
        let pages = Math.max(1, Math.floor((scrollW - marginX * 0.5) / vw) + 1);

        // Guard against single-image cover pages creating a phantom 2nd column
        if (isSingleImageOnlyPage() && scrollW <= vw + marginX) {
          pages = 1;
        }

        document.body.style.transform = prevTransform;
        state.totalPages = pages;
        return pages;
      }

      function applyPageOffset() {
        if (!document.body || state.mode !== 'paginated') return;
        const clamped = Math.max(0, Math.min(state.currentPage, state.totalPages - 1));
        state.currentPage = clamped;
        const offset = Math.round(clamped * state.pageWidth);
        document.body.style.transform = 'translateX(' + (-offset) + 'px)';
        state.fraction = state.totalPages <= 1 ? 0.0 : (clamped / (state.totalPages - 1));
        reportProgress();
      }

      function reportProgress() {
        if (!state.configured) return;
        if (state.mode === 'paginated') {
          const frac = state.totalPages <= 1 ? 0.0 : (state.currentPage / (state.totalPages - 1));
          state.fraction = frac;
          post({
            type: 'progress',
            mode: 'paginated',
            currentPage: state.currentPage + 1,
            totalPages: state.totalPages,
            fraction: frac,
            isLastPage: state.currentPage >= state.totalPages - 1
          });
        } else {
          const maxScroll = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
          const frac = maxScroll <= 2 ? 0.0 : Math.min(1.0, Math.max(0.0, window.scrollY / maxScroll));
          state.fraction = frac;
          post({
            type: 'progress',
            mode: 'scroll',
            currentPage: 1,
            totalPages: 1,
            fraction: frac,
            isLastPage: maxScroll <= 2 ? false : frac >= 0.99
          });
        }
      }

      function jumpToFragment(fragment) {
        if (!fragment) return false;
        const target = document.getElementById(fragment) || document.querySelector('[name="' + CSS.escape(fragment) + '"]');
        if (!target) return false;
        if (state.mode === 'paginated') {
          measureTotalPages();
          document.body.style.transform = 'translateX(0px)';
          const rect = target.getBoundingClientRect();
          const targetPage = Math.max(0, Math.min(state.totalPages - 1, Math.floor(rect.left / state.pageWidth)));
          state.currentPage = targetPage;
          applyPageOffset();
        } else {
          target.scrollIntoView({ behavior: 'instant', block: 'start' });
          window.scrollBy(0, -72);
          reportProgress();
        }
        return true;
      }

      function restoreFraction(fraction) {
        const f = Math.min(1.0, Math.max(0.0, Number(fraction) || 0));
        state.fraction = f;
        if (state.mode === 'paginated') {
          measureTotalPages();
          if (state.totalPages <= 1) {
            state.currentPage = 0;
          } else {
            state.currentPage = Math.round(f * (state.totalPages - 1));
          }
          applyPageOffset();
        } else {
          const maxScroll = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
          window.scrollTo(0, Math.round(f * maxScroll));
          reportProgress();
        }
      }

      function applyTargetPosition(cfg, fallbackFraction) {
        if (cfg.initialFragment) {
          measureTotalPages();
          if (!jumpToFragment(cfg.initialFragment)) {
            restoreFraction(0);
          }
        } else if (cfg.initialPosition === 'end') {
          restoreFraction(1.0);
        } else if (cfg.initialPosition === 'start') {
          restoreFraction(0.0);
        } else if (typeof cfg.initialFraction === 'number') {
          restoreFraction(cfg.initialFraction);
        } else {
          restoreFraction(fallbackFraction);
        }
      }

      function scheduleDynamicRelayout() {
        if (!state.configured) return;
        if (state.relayoutTimer) clearTimeout(state.relayoutTimer);
        state.relayoutTimer = setTimeout(function() {
          if (!state.configured) return;
          const savedFraction = state.fraction;
          if (state.mode === 'paginated') {
            const oldTotal = state.totalPages;
            const newTotal = measureTotalPages();
            if (newTotal !== oldTotal) {
              restoreFraction(savedFraction);
            }
          } else {
            reportProgress();
          }
        }, 60);
      }

      // Public API called from Swift
      window.__inkleaf = {
        configure: function(cfg) {
          const prevFraction = state.configured ? state.fraction : 0;
          state.configured = true;
          state.mode = cfg.mode || 'paginated';
          state.fontFamily = cfg.fontFamily || state.fontFamily;
          state.fontSize = cfg.fontSize || 18;
          state.hasPrevChapter = !!cfg.hasPrevChapter;
          state.hasNextChapter = !!cfg.hasNextChapter;
          state.prevLabel = cfg.prevLabel || 'Previous Chapter';
          state.nextLabel = cfg.nextLabel || 'Next Chapter';

          dismissFootnotePopup();
          applyStyles();
          // Immediate synchronous layout & progress report (no 1/1 flash!)
          applyTargetPosition(cfg, prevFraction);

          // Refine once next animation frame & fonts settle
          requestAnimationFrame(function() {
            if (!state.configured) return;
            applyTargetPosition(cfg, state.fraction);
          });
          if (document.fonts && document.fonts.ready) {
            document.fonts.ready.then(function() {
              scheduleDynamicRelayout();
            });
          }
        },
        nextPage: function() {
          if (state.mode !== 'paginated') return;
          dismissFootnotePopup();
          measureTotalPages();
          if (state.currentPage < state.totalPages - 1) {
            state.currentPage += 1;
            applyPageOffset();
          } else {
            post({ type: 'nextChapter' });
          }
        },
        prevPage: function() {
          if (state.mode !== 'paginated') return;
          dismissFootnotePopup();
          measureTotalPages();
          if (state.currentPage > 0) {
            state.currentPage -= 1;
            applyPageOffset();
          } else {
            post({ type: 'prevChapterAtEnd' });
          }
        },
        goToFragment: function(fragment) {
          dismissFootnotePopup();
          jumpToFragment(fragment);
        },
        goToFraction: function(fraction) {
          dismissFootnotePopup();
          restoreFraction(fraction);
        },
        relayout: function() {
          if (!state.configured) return;
          const saved = state.fraction;
          applyStyles();
          restoreFraction(saved);
          requestAnimationFrame(function() {
            if (state.configured) restoreFraction(saved);
          });
        }
      };

      // Footnote & edge-click / chrome-toggle handling
      document.addEventListener('click', function(e) {
        if (e.defaultPrevented) return;

        // Check if click was inside our footnote popup UI
        if (e.target && e.target.closest && e.target.closest('[data-inkleaf-ui="1"]')) {
          return;
        }

        // Intercept EPUB footnote links to show a clean E-Ink popup instead of jumping away
        const noteref = e.target && e.target.closest
          ? e.target.closest('a[epub\\:type="noteref"], a[role="doc-noteref"]')
          : null;
        if (noteref) {
          e.preventDefault();
          e.stopPropagation();
          let noteText = '';
          const iconImg = noteref.querySelector('img[alt]');
          if (iconImg && iconImg.getAttribute('alt')) {
            noteText = iconImg.getAttribute('alt').trim();
          }
          if (!noteText) {
            const href = noteref.getAttribute('href') || '';
            const hashIdx = href.indexOf('#');
            if (hashIdx >= 0) {
              const targetId = href.slice(hashIdx + 1);
              const aside = document.getElementById(targetId);
              if (aside) {
                noteText = (aside.innerText || aside.textContent || '').trim();
              }
            }
          }
          if (noteText) {
            showFootnotePopup(noteText);
            return;
          }
        }

        // Dismiss open footnote popup on any normal click
        if (document.getElementById('__inkleaf_footnote_popup')) {
          dismissFootnotePopup();
          return;
        }

        const selection = window.getSelection();
        if (selection && selection.toString().trim().length > 0) return;

        let node = e.target;
        while (node && node !== document.body) {
          const tag = (node.tagName || '').toLowerCase();
          if (tag === 'a' || tag === 'button' || tag === 'input' || tag === 'select' || tag === 'textarea') {
            return;
          }
          node = node.parentElement;
        }

        if (state.mode === 'paginated') {
          const x = e.clientX;
          const vw = window.innerWidth || state.pageWidth;
          if (x < vw * 0.24) {
            window.__inkleaf.prevPage();
          } else if (x > vw * 0.76) {
            window.__inkleaf.nextPage();
          } else {
            post({ type: 'toggleChrome' });
          }
        } else {
          post({ type: 'toggleChrome' });
        }
      }, false);

      // Scroll progress tracking in scroll mode
      window.addEventListener('scroll', function() {
        if (!state.configured || state.mode !== 'scroll') return;
        if (state.scrollReportTimer) clearTimeout(state.scrollReportTimer);
        state.scrollReportTimer = setTimeout(function() {
          reportProgress();
        }, 80);
      }, { passive: true });

      // Window resize relayout preserving reading position
      window.addEventListener('resize', function() {
        if (!state.configured) return;
        if (state.resizeTimer) clearTimeout(state.resizeTimer);
        state.resizeTimer = setTimeout(function() {
          window.__inkleaf.relayout();
        }, 90);
      });

      // Re-measure once images finish loading (only AFTER configured!)
      window.addEventListener('load', function() {
        if (!state.configured) return;
        scheduleDynamicRelayout();
      });

      post({ type: 'ready' });
    })();
    """#

    public static func configureCallJS(
        config: Configuration,
        initialPosition: String? = nil,
        initialFraction: Double? = nil,
        initialFragment: String? = nil
    ) -> String {
        var dict: [String: Any] = [
            "mode": config.mode.rawValue,
            "fontFamily": config.fontFamilyCSS,
            "fontSize": config.fontSizePx,
            "hasPrevChapter": config.hasPrevChapter,
            "hasNextChapter": config.hasNextChapter,
            "prevLabel": config.prevChapterLabel,
            "nextLabel": config.nextChapterLabel
        ]
        if let initialPosition {
            dict["initialPosition"] = initialPosition
        }
        if let initialFraction {
            dict["initialFraction"] = initialFraction
        }
        if let initialFragment {
            dict["initialFragment"] = initialFragment
        }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: dict),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return ""
        }
        return "window.__inkleaf && window.__inkleaf.configure(\(jsonString));"
    }
}
