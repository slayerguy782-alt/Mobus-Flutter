/**
 * Copyright 2018 Google Inc. All Rights Reserved.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *     http://www.apache.org/licenses/LICENSE-2.0
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

// If the loader is already loaded, just stop.
if (!self.define) {
  let registry = {};

  // Used for `eval` and `importScripts` where we can't get script URL by other means.
  // In both cases, it's safe to use a global var because those functions are synchronous.
  let nextDefineUri;

  const singleRequire = (uri, parentUri) => {
    uri = new URL(uri + ".js", parentUri).href;
    return registry[uri] || (
      
        new Promise(resolve => {
          if ("document" in self) {
            const script = document.createElement("script");
            script.src = uri;
            script.onload = resolve;
            document.head.appendChild(script);
          } else {
            nextDefineUri = uri;
            importScripts(uri);
            resolve();
          }
        })
      
      .then(() => {
        let promise = registry[uri];
        if (!promise) {
          throw new Error(`Module ${uri} didn’t register its module`);
        }
        return promise;
      })
    );
  };

  self.define = (depsNames, factory) => {
    const uri = nextDefineUri || ("document" in self ? document.currentScript.src : "") || location.href;
    if (registry[uri]) {
      // Module is already loading or loaded.
      return;
    }
    let exports = {};
    const require = depUri => singleRequire(depUri, uri);
    const specialDeps = {
      module: { uri },
      exports,
      require
    };
    registry[uri] = Promise.all(depsNames.map(
      depName => specialDeps[depName] || require(depName)
    )).then(deps => {
      factory(...deps);
      return exports;
    });
  };
}
define(['./workbox-7e5eb42b'], (function (workbox) { 'use strict';

  self.skipWaiting();
  workbox.clientsClaim();
  /**
   * The precacheAndRoute() method efficiently caches and responds to
   * requests for URLs in the manifest.
   * See https://goo.gl/S9QRab
   */
  workbox.precacheAndRoute([{
    "url": "registerSW.js",
    "revision": "1872c500de691dce40960bb85481de07"
  }, {
    "url": "index.html",
    "revision": "8731866ccb75de9466c9cecb52d0cb5d"
  }, {
    "url": "assets/web-DoPyf4v8.js",
    "revision": null
  }, {
    "url": "assets/web-CxsSRswS.js",
    "revision": null
  }, {
    "url": "assets/useTelemetrySocket-BbhbSSk2.js",
    "revision": null
  }, {
    "url": "assets/smartphone-BZTHxySQ.js",
    "revision": null
  }, {
    "url": "assets/siren-Bw6faycR.js",
    "revision": null
  }, {
    "url": "assets/shield-check-mxCiLuHJ.js",
    "revision": null
  }, {
    "url": "assets/rolldown-runtime-BCiCTKAo.js",
    "revision": null
  }, {
    "url": "assets/pptxgen.es-CXgWnE0E.js",
    "revision": null
  }, {
    "url": "assets/phone-BJWpdJUL.js",
    "revision": null
  }, {
    "url": "assets/operations-DIql-HsV.js",
    "revision": null
  }, {
    "url": "assets/leaflet-src-Cdyizt66.js",
    "revision": null
  }, {
    "url": "assets/invoice-pdf-vh-t_kPv.css",
    "revision": null
  }, {
    "url": "assets/invoice-pdf-DrmQRisR.js",
    "revision": null
  }, {
    "url": "assets/index-CoHNmXgw.css",
    "revision": null
  }, {
    "url": "assets/index-8MDZtqko.js",
    "revision": null
  }, {
    "url": "assets/dist-BD91r3g6.js",
    "revision": null
  }, {
    "url": "assets/clipboard-list-CbbqQ2sr.js",
    "revision": null
  }, {
    "url": "assets/circle-check-B5Zi65yH.js",
    "revision": null
  }, {
    "url": "assets/admin-dashboard-CD_K94e9.js",
    "revision": null
  }, {
    "url": "assets/__vite-browser-external-DGgK3jMU.js",
    "revision": null
  }, {
    "url": "assets/SchoolPortalView-DqwWLBdM.js",
    "revision": null
  }, {
    "url": "assets/NativeMobileApp-DEaTvGjA.js",
    "revision": null
  }, {
    "url": "assets/MobileAppEntry-B5bK_jP2.js",
    "revision": null
  }, {
    "url": "assets/DeckView-RTh2c9yF.js",
    "revision": null
  }, {
    "url": "assets/ContractRequestPage-DEl2k5_m.js",
    "revision": null
  }, {
    "url": "assets/AdminView-BMMUMy5b.js",
    "revision": null
  }, {
    "url": "apple-touch-icon.png",
    "revision": "2e1f8e05376e0db5f3135e5b92806354"
  }, {
    "url": "mobus-logo-1024.png",
    "revision": "28f5c02407a01699f0f5f1e330f1ba27"
  }, {
    "url": "pwa-192x192.png",
    "revision": "e12acee5439dd31f488273b3bc382028"
  }, {
    "url": "pwa-512x512.png",
    "revision": "22579a7f1aae2bbf1c31dd8ca30ebc67"
  }, {
    "url": "pwa-maskable-512x512.png",
    "revision": "6913860f478ad2a3e9ba5dc45b76deb2"
  }, {
    "url": "manifest.webmanifest",
    "revision": "c679d570d2180ce8fc580bbb10a49d52"
  }], {});
  workbox.cleanupOutdatedCaches();
  workbox.registerRoute(new workbox.NavigationRoute(workbox.createHandlerBoundToURL("index.html"), {
    denylist: [/^\/api\//, /^\/ws\//]
  }));

}));
