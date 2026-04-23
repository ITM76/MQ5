//+------------------------------------------------------------------+
//|                                              HighLowBrackout.mq5 |
//|                                  Copyright 2022, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2022, MetaQuotes Ltd."
#property link "https://www.mql5.com"
#property version "1.00"

//+------------------------------------------------------------------+
//| Include                                                          |
//+------------------------------------------------------------------+
#include <GraphicalPanel.mqh>
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
static input long InpMagicnumber = 123456;
static input double InpLots = 1;
input int InpBars = 20;
input int InpIndexFilter = 0;
input int InpSizeFilter = 0;
input int InpBarsN = 3;
input double InpTakeProfit = 20;
input double InpCommition = 3.25;
input double InpDayProfit = 50;
input double InpStartHeadgValue = -30;
//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
datetime lastKnownDay = 0;
double high = 0;
double low = 0;
int heighIdx = 0;
int lowIdx = 0;
double highestHigh = 0;
double lowestLow = DBL_MAX;
CTrade trade;
CGraphicalPanel panel;
ulong cntBuy, cntSell;
MqlTick currentTick, previousTick;
double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = DBL_MIN;
double currentSellProfitMax = DBL_MIN;
double dayProfit = 0;
int currentSpreadPoints = 0;
double recoveryPoint = 0;
double recoveryProfit = 0;
int ma8;

ulong buyPos, sellPos;
double buyStartPosition, buySLPosition;
double sellStartPosition, sellSLPosition;
int account, equity;
double fastMA8[];
int stopTicket = -1;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // set magic number
    trade.SetExpertMagicNumber(InpMagicnumber);
    ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
    cntBuy = 0;
    cntSell = 0;
    account = 0;
    equity = 0;
    dayProfit = 0;
    recoveryProfit = 0;
    // panel.OnInit();
    return (INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //---
    panel.Destroy();
}
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{

    currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

    CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);

    stopTicket = 248;
    // get tick
    previousTick = currentTick;
    if (!SymbolInfoTick(_Symbol, currentTick))
    {
        Print("Failed to get current tick!");
        return;
    }

    if (IsNewDay())
    {
        // dayProfit = 0;
    }
    if (IsNewBar())
    {
        HighLow1();
        // HighLow2();
    }
    GetProfitPositions();

    if (currentBuyProfitMax < currentBuyProfit)
    {
        currentBuyProfitMax = currentBuyProfit;
    }
    if (currentSellProfitMax < currentSellProfit)
    {
        currentSellProfitMax = currentSellProfit;
    }

    OpenPositionCheck(false);
    ClosePositionCheck();

    Comment("Spred: ", IntegerToString(currentSpreadPoints), "\n",
            "Day profit: ", DoubleToString(dayProfit), "\n",
            "Recovery point: ", DoubleToString(recoveryProfit + currentProfit), "\n",
            "Current buy profit Max: ", DoubleToString(currentBuyProfitMax), "\n",
            "Current sell profit Max: ", DoubleToString(currentSellProfitMax), "\n");
}
//+----------------------------------------------------------------------------------------------------+
void OpenPositionCheck(bool isNewBar)
{
    double close0 = iClose(_Symbol, PERIOD_CURRENT, 1);
    double open0 = iOpen(_Symbol, PERIOD_CURRENT, 1);
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

    if (currentSpreadPoints < 10)
    {
        if (cntBuy == 0 && cntSell == 0)
        {
            Print("1");
            executeBuy();
            equity = equity - (currentSpreadPoints + 6);
            double sl = currentTick.ask - (20 * _Point) - (6 * _Point);
            buySLPosition = NormalizeDouble(sl, _Digits);
            buyStartPosition = NormalizeDouble(currentTick.ask, _Digits);
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition;
            executeSell();
            equity = equity - (currentSpreadPoints + 6);
            sl = currentTick.bid + (6 * _Point) + (20 * _Point);
            sellSLPosition = NormalizeDouble(sl, _Digits);
            sellStartPosition = NormalizeDouble(currentTick.bid, _Digits);
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition;
        }
    }
}

void ClosePositionCheck()
{
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    if (cntBuy > 0 && cntSell > 0)
    {
        if (ask > buyStartPosition)
        {
            int candle = 0;
            for (int i = 1; i < 5; i += 1)
            {
                if (iClose(_Symbol, PERIOD_CURRENT, i) < iOpen(_Symbol, PERIOD_CURRENT, i))
                {
                    candle = i;
                    break;
                }
            }
            if (candle > 0)
            {
                double hc = iHighest(_Symbol, PERIOD_CURRENT, MODE_CLOSE, 10, candle);
                double h = iClose(_Symbol, PERIOD_CURRENT, hc);
                if ((h + (20 * _Point)) < ask)
                {
                    equity = equity + (sellStartPosition - bid) * 100000;
                    Print("5");
                    dayProfit += currentSellProfit - InpCommition;
                    processClose(cntSell);
                }
            }
        }
        if (bid < sellStartPosition)
        {
            int candle = 0;
            for (int i = 1; i < 5; i += 1)
            {
                if (iClose(_Symbol, PERIOD_CURRENT, i) > iOpen(_Symbol, PERIOD_CURRENT, i))
                {
                    candle = i;
                    break;
                }
            }
            if (candle > 0)
            {
                double lc = iLowest(_Symbol, PERIOD_CURRENT, MODE_CLOSE, 10, candle);
                double l = iClose(_Symbol, PERIOD_CURRENT, lc);
                if ((l - (20 * _Point)) > bid)
                {
                    equity = equity + (ask - buyStartPosition) * 100000;
                    Print("4");
                    dayProfit += currentBuyProfit - InpCommition;
                    processClose(cntBuy);
                }
            }
        }
    }

    double state = equity;
    if (cntBuy > 0)
    {
        state = state + (ask - buyStartPosition) * 100000;
    }
    if (cntSell > 0)
    {
        state = state + (sellStartPosition - bid) * 100000;
    }
    if (state > 20)
    {
        account += state;
        equity = 0;
        if (cntBuy > 0)
        {
            Print("2");
            dayProfit += currentBuyProfit - InpCommition;
            processClose(cntBuy);
        }
        if (cntSell > 0)
        {
            Print("3");
            dayProfit += currentSellProfit - InpCommition;
            processClose(cntSell);
        }
    }
}

//+----------------------------------------------------------------------------------------------------+
void HighLow1()
{
    // calculate heigh/low
    heighIdx = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBars, 1);
    lowIdx = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpBars, 1);
    high = iHigh(_Symbol, PERIOD_CURRENT, heighIdx);
    low = iLow(_Symbol, PERIOD_CURRENT, lowIdx);

    datetime time1 = iTime(_Symbol, PERIOD_CURRENT, InpBars);
    datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

    // heigh
    ObjectDelete(NULL, "high");
    ObjectCreate(NULL, "high", OBJ_TREND, 0, time1, high, time2, high);
    ObjectSetInteger(NULL, "high", OBJPROP_WIDTH, 3);
    ObjectSetInteger(NULL, "high", OBJPROP_COLOR, CheckIndexFilter(heighIdx) && CheckSizeFilter() ? clrLime : clrBlack);

    // low
    ObjectDelete(NULL, "low");
    ObjectCreate(NULL, "low", OBJ_TREND, 0, time1, low, time2, low);
    ObjectSetInteger(NULL, "low", OBJPROP_WIDTH, 3);
    ObjectSetInteger(NULL, "low", OBJPROP_COLOR, CheckIndexFilter(lowIdx) && CheckSizeFilter() ? clrLime : clrBlack);

    // index filter
    ObjectDelete(NULL, "indexFilter");
    if (InpIndexFilter > 0)
    {
        datetime timeIF1 = iTime(_Symbol, PERIOD_CURRENT, (int)(InpBars - round(InpBars * InpIndexFilter * 0.01)));
        datetime timeIF2 = iTime(_Symbol, PERIOD_CURRENT, (int)(round(InpBars * InpIndexFilter * 0.01)));
        ObjectCreate(NULL, "indexFilter", OBJ_TREND, 0, timeIF1, low, timeIF2, high);
        ObjectSetInteger(NULL, "indexFilter", OBJPROP_BACK, true);
        ObjectSetInteger(NULL, "indexFilter", OBJPROP_FILL, true);
        ObjectSetInteger(NULL, "indexFilter", OBJPROP_COLOR, clrMintCream);
    }

    // text
    ObjectDelete(NULL, "text");
    ObjectCreate(NULL, "text", OBJ_TEXT, 0, time2, low);
    ObjectSetInteger(NULL, "text", OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
    ObjectSetInteger(NULL, "text", OBJPROP_COLOR, clrWhite);
    ObjectSetString(NULL, "text", OBJPROP_TEXT, "Bars:" + (string)InpBars + " index filter:" + DoubleToString(PipsBetwing(high, low), 0) + " high index:" + (string)heighIdx + " low index:" + (string)lowIdx + " size:" + DoubleToString((high - low) / _Point));
}

void HighLow2()
{
    highestHigh = 0;
    lowestLow = DBL_MAX;
    for (int i = InpBarsN + 1; i < 50; i++)
    {
        double high = iHigh(_Symbol, PERIOD_CURRENT, i);
        if (iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
        {
            highestHigh = MathMax(high, highestHigh);
        }
        double low = iLow(_Symbol, PERIOD_CURRENT, i);
        if (iLowest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
        {
            lowestLow = MathMin(low, lowestLow);
        }
    }

    datetime time1 = iTime(_Symbol, PERIOD_CURRENT, 50);
    datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

    // heigh
    ObjectDelete(NULL, "high2");
    ObjectCreate(NULL, "high2", OBJ_TREND, 0, time1, highestHigh, time2, highestHigh);
    ObjectSetInteger(NULL, "high2", OBJPROP_WIDTH, 3);
    ObjectSetInteger(NULL, "high2", OBJPROP_COLOR, clrRed);

    // low
    ObjectDelete(NULL, "low2");
    ObjectCreate(NULL, "low2", OBJ_TREND, 0, time1, lowestLow, time2, lowestLow);
    ObjectSetInteger(NULL, "low2", OBJPROP_WIDTH, 3);
    ObjectSetInteger(NULL, "low2", OBJPROP_COLOR, clrRed);
}

void processClose(ulong &position)
{

    if (position <= 0)
        return;
    if (OrderSelect(position))
        return;

    CPositionInfo pos;
    if (!pos.SelectByTicket(position))
    {
        position = 0;
        return;
    }
    else
    {
        trade.PositionClose(pos.Ticket());
        position = 0;
    }
}

void executeBuy()
{
    trade.Buy(InpLots, _Symbol, currentTick.ask, 0, 0);
    cntBuy = trade.ResultOrder();
    if (cntBuy == stopTicket)
    {
        int stop = 1;
    }
}

void executeSell()
{

    trade.Sell(InpLots, _Symbol, currentTick.bid, 0, 0);
    cntSell = trade.ResultOrder();
    if (cntSell == stopTicket)
    {
        int stop = 1;
    }
}

bool IsNewBar()
{
    static datetime previousTime = 0;
    datetime currentTime = iTime(_Symbol, PERIOD_CURRENT, 0);
    if (previousTime != currentTime)
    {
        previousTime = currentTime;
        return true;
    }
    return false;
}

bool IsNewDay()
{
    datetime currentTime = TimeCurrent();              // Get the current server time
    datetime currentDay = currentTime / 86400 * 86400; // Normalize to the start of the day (00:00)

    if (lastKnownDay != currentDay)
    {
        lastKnownDay = currentDay;
        return true;
    }
    return false;
}

double PipsBetwing(double value1, double value2)
{
    double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    double pipsDifference = (value1 - value2) / pipSize;
    return round(pipsDifference * 0.1);
}

bool CheckSizeFilter()
{

    if (InpSizeFilter > 0 && (high - low) > InpSizeFilter * _Point)
    {
        return false;
    }

    return true;
}

bool CheckIndexFilter(int index)
{

    if (InpIndexFilter > 0 && (index <= round(InpBars * InpIndexFilter * 0.01) || index > round(InpBars * InpIndexFilter * 0.01)))
    {
        return false;
    }

    return true;
}

bool NormalizePrice(double &price)
{

    double tickSize = 0;
    if (!SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE, tickSize))
    {
        Print("Failed to get tick size!");
        return false;
    }
    price = NormalizeDouble(MathRound(price / tickSize) * tickSize, _Digits);

    return true;
}

bool GetProfitPositions()
{

    currentProfit = 0;
    currentBuyProfit = 0;
    currentSellProfit = 0;
    CPositionInfo pos;
    if (cntBuy > 0 && pos.SelectByTicket(cntBuy))
    {
        double profit = PositionGetDouble(POSITION_PROFIT);
        currentProfit += profit;
        currentBuyProfit += profit;
    }
    if (cntSell > 0 && pos.SelectByTicket(cntSell))
    {
        double profit = PositionGetDouble(POSITION_PROFIT);
        currentProfit += profit;
        currentSellProfit += profit;
    }
    return true;
}