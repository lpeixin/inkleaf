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
        resizeTimer: null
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

      function ensureEndSentinel() {
        let el = document.getElementById('__inkleaf_end');
        if (!el && document.body) {
          el = document.createElement('span');
          el.id = '__inkleaf_end';
          el.style.display = 'inline-block';
          el.style.width = '1px';
          el.style.height = '1px';
          el.style.visibility = 'hidden';
          document.body.appendChild(el);
        }
        return el;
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
        const vw = Math.max(320, window.innerWidth || 900);
        const vh = Math.max(320, window.innerHeight || 700);
        state.pageWidth = vw;
        const marginX = computeMargins(vw);
        const colWidth = Math.max(220, vw - marginX * 2);
        const colGap = marginX * 2;
        const topPad = 56;
        const bottomPad = 52;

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
          p, li, dd, dt, blockquote {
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
            margin-top: 1.2em;
            margin-bottom: 0.6em;
            break-after: avoid;
            page-break-after: avoid;
          }
          h1 { font-size: ${Math.round(state.fontSize * 1.55)}px !important; }
          h2 { font-size: ${Math.round(state.fontSize * 1.32)}px !important; }
          h3 { font-size: ${Math.round(state.fontSize * 1.15)}px !important; }
          a {
            color: #1A1A1A !important;
            text-decoration: underline;
            text-decoration-color: #6E6B64;
            text-underline-offset: 3px;
          }
          blockquote {
            border-left: 2px solid #1A1A1A !important;
            padding-left: 1em !important;
            margin-left: 0.25em !important;
            color: #44423D !important;
          }
          pre, code {
            font-family: Menlo, "SF Mono", "PingFang SC", monospace !important;
            font-size: ${Math.max(12, state.fontSize - 2)}px !important;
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
          img {
            display: block;
            margin: 1em auto;
            max-height: ${Math.max(200, vh - 140)}px !important;
            object-fit: contain;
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
              padding: 64px 40px 88px 40px !important;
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
      }

      function measureTotalPages() {
        if (!document.body || state.mode !== 'paginated') {
          state.totalPages = 1;
          return 1;
        }
        const vw = state.pageWidth;
        // Reset transform temporarily to measure true layout geometry cleanly
        const prevTransform = document.body.style.transform;
        document.body.style.transform = 'translateX(0px)';

        const marginX = computeMargins(vw);
        const endEl = ensureEndSentinel();
        let sentinelPages = 1;
        if (endEl) {
          const rect = endEl.getBoundingClientRect();
          if (rect.left >= 0) {
            sentinelPages = Math.max(1, Math.floor(rect.left / vw) + 1);
          }
        }
        const scrollPages = Math.max(1, Math.floor((document.body.scrollWidth - marginX * 0.5) / vw) + 1);
        const computed = Math.max(1, sentinelPages, scrollPages);
        document.body.style.transform = prevTransform;
        state.totalPages = computed;
        return computed;
      }

      function applyPageOffset() {
        if (!document.body || state.mode !== 'paginated') return;
        const clamped = Math.max(0, Math.min(state.currentPage, state.totalPages - 1));
        state.currentPage = clamped;
        const offset = Math.round(clamped * state.pageWidth);
        document.body.style.transform = 'translateX(' + (-offset) + 'px)';
        state.fraction = state.totalPages <= 1 ? 1.0 : (clamped / (state.totalPages - 1));
        reportProgress();
      }

      function reportProgress() {
        if (state.mode === 'paginated') {
          post({
            type: 'progress',
            mode: 'paginated',
            currentPage: state.currentPage + 1,
            totalPages: state.totalPages,
            fraction: state.totalPages <= 1 ? 1.0 : (state.currentPage / (state.totalPages - 1))
          });
        } else {
          const maxScroll = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
          const frac = maxScroll <= 2 ? 1.0 : Math.min(1.0, Math.max(0.0, window.scrollY / maxScroll));
          state.fraction = frac;
          post({
            type: 'progress',
            mode: 'scroll',
            currentPage: 1,
            totalPages: 1,
            fraction: frac
          });
        }
      }

      function jumpToFragment(fragment) {
        if (!fragment) return false;
        const target = document.getElementById(fragment) || document.querySelector('[name="' + CSS.escape(fragment) + '"]');
        if (!target) return false;
        if (state.mode === 'paginated') {
          document.body.style.transform = 'translateX(0px)';
          const rect = target.getBoundingClientRect();
          const targetPage = Math.max(0, Math.min(state.totalPages - 1, Math.floor(rect.left / state.pageWidth)));
          state.currentPage = targetPage;
          applyPageOffset();
        } else {
          target.scrollIntoView({ behavior: 'instant', block: 'start' });
          window.scrollBy(0, -48);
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

      // Public API called from Swift
      window.__inkleaf = {
        configure: function(cfg) {
          const prevFraction = state.fraction;
          state.mode = cfg.mode || 'paginated';
          state.fontFamily = cfg.fontFamily || state.fontFamily;
          state.fontSize = cfg.fontSize || 18;
          state.hasPrevChapter = !!cfg.hasPrevChapter;
          state.hasNextChapter = !!cfg.hasNextChapter;
          state.prevLabel = cfg.prevLabel || 'Previous Chapter';
          state.nextLabel = cfg.nextLabel || 'Next Chapter';

          applyStyles();
          ensureEndSentinel();

          requestAnimationFrame(function() {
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
              restoreFraction(prevFraction);
            }
          });
        },
        nextPage: function() {
          if (state.mode !== 'paginated') return;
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
          measureTotalPages();
          if (state.currentPage > 0) {
            state.currentPage -= 1;
            applyPageOffset();
          } else {
            post({ type: 'prevChapterAtEnd' });
          }
        },
        goToFragment: function(fragment) {
          jumpToFragment(fragment);
        },
        relayout: function() {
          const saved = state.fraction;
          applyStyles();
          requestAnimationFrame(function() {
            restoreFraction(saved);
          });
        }
      };

      // Click handling: edge page turn (paginated) or toggle chrome (center / scroll)
      document.addEventListener('click', function(e) {
        if (e.defaultPrevented) return;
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

      // Keyboard navigation inside WebView
      document.addEventListener('keydown', function(e) {
        if (e.metaKey || e.ctrlKey || e.altKey) return;
        if (state.mode === 'paginated') {
          if (e.key === 'ArrowRight' || e.key === 'PageDown') {
            e.preventDefault();
            window.__inkleaf.nextPage();
          } else if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
            e.preventDefault();
            window.__inkleaf.prevPage();
          } else if (e.key === ' ' || e.code === 'Space') {
            e.preventDefault();
            if (e.shiftKey) {
              window.__inkleaf.prevPage();
            } else {
              window.__inkleaf.nextPage();
            }
          }
        }
      }, false);

      // Scroll progress tracking in scroll mode
      window.addEventListener('scroll', function() {
        if (state.mode !== 'scroll') return;
        if (state.scrollReportTimer) clearTimeout(state.scrollReportTimer);
        state.scrollReportTimer = setTimeout(function() {
          reportProgress();
        }, 80);
      }, { passive: true });

      // Window resize relayout preserving reading position
      window.addEventListener('resize', function() {
        if (state.resizeTimer) clearTimeout(state.resizeTimer);
        state.resizeTimer = setTimeout(function() {
          window.__inkleaf.relayout();
        }, 90);
      });

      // Re-measure once images finish loading
      window.addEventListener('load', function() {
        if (state.mode === 'paginated') {
          const saved = state.fraction;
          measureTotalPages();
          restoreFraction(saved);
        } else {
          reportProgress();
        }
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
