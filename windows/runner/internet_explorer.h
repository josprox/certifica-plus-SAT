#pragma once

#include <windows.h>
#include <exdisp.h>
#include <wrl/client.h>

// The runner initializes COM on its platform thread. Only a blank page is
// exposed to Flutter. No file path, URL or user credential crosses the channel.
inline HRESULT OpenBlankInternetExplorer() {
  CLSID browser_class{};
  HRESULT hr = CLSIDFromProgID(L"InternetExplorer.Application", &browser_class);
  if (FAILED(hr)) return hr;

  Microsoft::WRL::ComPtr<IWebBrowser2> browser;
  hr = CoCreateInstance(browser_class, nullptr, CLSCTX_LOCAL_SERVER,
                        IID_PPV_ARGS(browser.GetAddressOf()));
  if (FAILED(hr)) return hr;

  BSTR address = SysAllocString(L"about:blank");
  if (!address) return E_OUTOFMEMORY;
  hr = browser->put_Visible(VARIANT_TRUE);
  if (SUCCEEDED(hr)) {
    VARIANT missing{};
    missing.vt = VT_ERROR;
    missing.scode = DISP_E_PARAMNOTFOUND;
    hr = browser->Navigate(address, &missing, &missing, &missing, &missing);
  }
  SysFreeString(address);
  return hr;
}
