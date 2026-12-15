# Exchange Rates

![The widget: BTC-USD down over a month on Coinbase, USD-RUB up over a month at the Central Bank of Russia, with dates from 16 Nov to 14 Dec under the charts, and the time of the last update with a Refresh button at the bottom](docs/screenshot.png)

A KDE Plasma 6 desktop widget showing currency and crypto rates, each with a sparkline of its recent history. It shows BTC-USD and USD-RUB until you choose your own pairs in its settings, up to 8.

Each chart shows one value a day over the period chosen in the settings: 1 week, 1 month (the default), 3 months or 1 year. Rates update hourly, and the Refresh button updates them at any time. Beside it is the time of the last update, or the names of the pairs that could not be updated. Each pair's rate comes from a source picked by its currencies:

- **A pair with RUB**, such as USD-RUB or RUB-CNY: the Central Bank of Russia official rate.
- **Two other major currencies**, such as EUR-USD: the European Central Bank rate, through Frankfurter.
- **Anything else**, such as BTC-USD or ETH-EUR: Coinbase. Today's value is the latest price.

The settings list every pair the three sources offer, searchable by code or currency name.

The dashed line is the value at the start of the period, and the change under the price is measured from it: green when the rate is above it, red when below. Dates under the bottom chart mark the period, shared by all the charts above it.

## Install

Download the `.plasmoid` file from the [KDE Store](https://store.kde.org/p/2384368) or the [latest release](https://github.com/np25071984/rates-widget/releases/latest) and run:

```sh
kpackagetool6 --type Plasma/Applet --install rates-widget-1.1.0.plasmoid
```

Or, from this repository:

```sh
./install.sh
```

Then right-click the desktop > Add or Manage Widgets > Exchange Rates, and right-click the widget > Configure to choose pairs. `./build.sh` makes a `.plasmoid` file in `dist/` to share.

To update, run `./install.sh` again, or the first command with `--upgrade` in place of `--install`.