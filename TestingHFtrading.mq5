//+------------------------------------------------------------------+
//|                                                  FastMomentum.mq5 |
//|                        Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link      "https://www.mql5.com"
#property version   "1.00"

//--- Input parameters
input group "=== Trading Settings ==="
input double   LotSize = 0.1;           // Lot size
input int      StopLoss = 200;          // Stop Loss in points
input int      TakeProfit = 400;        // Take Profit in points
input int      MagicNumber = 12345;     // Magic Number
input bool     UseTrailingStop = false; // Use trailing stop
input int      TrailingStop = 100;      // Trailing Stop in points

input group "=== Momentum Settings ==="
input int      RSIPeriod = 14;          // RSI Period
input double   RSIOverbought = 65;      // RSI Overbought level (reduced from 70)
input double   RSIOversold = 35;        // RSI Oversold level (increased from 30)
input int      ROCPeriod = 5;           // ROC Period (reduced from 10)
input double   ROCThreshold = 1.0;      // ROC Threshold (%) (reduced from 2.5%)

input group "=== Volume Settings ==="
input int      VolumeMAPeriod = 5;      // Volume MA Period
input double   VolumeSpikeMultiplier = 1.8; // Volume Spike Multiplier (reduced from 2.0)

input group "=== ADX Filter ==="
input bool     UseADXFilter = false;    // Use ADX Filter (disabled for now)
input int      ADXPeriod = 14;          // ADX Period
input int      ADXThreshold = 20;       // ADX Minimum Strength (reduced from 25)

input group "=== Risk Management ==="
input int      MaxSpread = 50;          // Maximum allowed spread (points) (increased from 30)
input int      MinBars = 20;            // Minimum bars required (reduced from 50)

//--- Global variables
int rsi_handle, adx_handle, volume_handle;
double previous_volume_ma = 0;
int last_debug_bar = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Create indicator handles
    rsi_handle = iRSI(_Symbol, _Period, RSIPeriod, PRICE_CLOSE);
    volume_handle = iVolumes(_Symbol, _Period, VOLUME_TICK);
    
    if(UseADXFilter)
        adx_handle = iADX(_Symbol, _Period, ADXPeriod);
    
    //--- Check if handles are created successfully
    if(rsi_handle == INVALID_HANDLE || volume_handle == INVALID_HANDLE)
    {
        Print("Error creating indicator handles");
        return(INIT_FAILED);
    }
    
    if(UseADXFilter && adx_handle == INVALID_HANDLE)
    {
        Print("Error creating ADX handle");
        return(INIT_FAILED);
    }
    
    Print("Fast Momentum EA initialized successfully");
    Print("Trading Conditions: RSI ", RSIOversold, "-", RSIOverbought, " | ROC: ", ROCThreshold, "% | Volume Spike: ", VolumeSpikeMultiplier, "x");
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicator handles
    if(rsi_handle != INVALID_HANDLE) IndicatorRelease(rsi_handle);
    if(volume_handle != INVALID_HANDLE) IndicatorRelease(volume_handle);
    if(adx_handle != INVALID_HANDLE) IndicatorRelease(adx_handle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    //--- Check if we have enough bars
    if(Bars(_Symbol, _Period) < MinBars)
        return;
    
    //--- Check spread
    int current_spread = GetSpread();
    if(current_spread > MaxSpread)
    {
        Print("Spread too high: ", current_spread, " > ", MaxSpread);
        return;
    }
    
    //--- Check if trading is allowed
    if(!IsTradingAllowed())
        return;
    
    //--- Check for new bar (trade once per bar to avoid over-trading)
    static datetime last_bar = 0;
    datetime current_bar = iTime(_Symbol, _Period, 0);
    if(last_bar == current_bar)
        return;
    last_bar = current_bar;
    
    //--- Get indicator values
    double rsi_values[3], volume_values[10];
    double adx_values[3] = {0}, plus_di[3] = {0}, minus_di[3] = {0};
    
    if(CopyBuffer(rsi_handle, 0, 0, 3, rsi_values) < 3) 
    {
        Print("Error copying RSI buffer");
        return;
    }
    if(CopyBuffer(volume_handle, 0, 0, 10, volume_values) < 10) 
    {
        Print("Error copying Volume buffer");
        return;
    }
    
    //--- Calculate ROC values
    double roc_values[3];
    if(!CalculateROC(roc_values, ROCPeriod))
    {
        Print("Error calculating ROC");
        return;
    }
    
    if(UseADXFilter)
    {
        if(CopyBuffer(adx_handle, 0, 0, 3, adx_values) < 3) return;
        if(CopyBuffer(adx_handle, 1, 0, 3, plus_di) < 3) return;
        if(CopyBuffer(adx_handle, 2, 0, 3, minus_di) < 3) return;
    }
    
    //--- Calculate current volume MA and check for spike
    double current_volume_ma = CalculateMA(volume_values, VolumeMAPeriod);
    bool volume_spike = (previous_volume_ma > 0) && (current_volume_ma > (previous_volume_ma * VolumeSpikeMultiplier));
    previous_volume_ma = current_volume_ma;
    
    //--- Debug output every 10 bars
    int current_bar_number = Bars(_Symbol, _Period);
    if(current_bar_number % 10 == 0 && current_bar_number != last_debug_bar)
    {
        last_debug_bar = current_bar_number;
        Print("Current Values - RSI: ", rsi_values[0], " | ROC: ", roc_values[0], "% | Volume MA: ", current_volume_ma, " | Volume Spike: ", volume_spike);
    }
    
    //--- Check for trading signals
    CheckForSignals(rsi_values, roc_values, volume_spike, adx_values, plus_di, minus_di);
    
    //--- Manage trailing stops
    if(UseTrailingStop)
        ManageTrailingStop();
}

//+------------------------------------------------------------------+
//| Calculate Rate of Change manually                                |
//+------------------------------------------------------------------+
bool CalculateROC(double &roc_buffer[], int period)
{
    int size = 3;
    if(ArrayResize(roc_buffer, size) < size)
        return false;
    
    // Get current and historical close prices
    double current_close = iClose(_Symbol, _Period, 0);
    double previous_close = iClose(_Symbol, _Period, period);
    
    if(previous_close == 0)
        return false;
    
    // Calculate ROC as percentage: ((Current - Previous) / Previous) * 100
    roc_buffer[0] = ((current_close - previous_close) / previous_close) * 100.0;
    
    // Calculate previous ROC values for comparison
    double close_1 = iClose(_Symbol, _Period, 1);
    double close_1_prev = iClose(_Symbol, _Period, period + 1);
    if(close_1_prev != 0)
        roc_buffer[1] = ((close_1 - close_1_prev) / close_1_prev) * 100.0;
    
    double close_2 = iClose(_Symbol, _Period, 2);
    double close_2_prev = iClose(_Symbol, _Period, period + 2);
    if(close_2_prev != 0)
        roc_buffer[2] = ((close_2 - close_2_prev) / close_2_prev) * 100.0;
    
    return true;
}

//+------------------------------------------------------------------+
//| Check if trading is allowed                                      |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
    if(!SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE))
        return false;
    
    if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        return false;
    
    if(!MQL5InfoInteger(MQL5_TRADE_ALLOWED))
        return false;
    
    return true;
}

//+------------------------------------------------------------------+
//| Check for trading signals                                        |
//+------------------------------------------------------------------+
void CheckForSignals(double &rsi[], double &roc[], bool volume_spike, 
                     double &adx[], double &plus_di[], double &minus_di[])
{
    double current_rsi = rsi[0];
    double previous_rsi = rsi[1];
    double current_roc = roc[0];
    
    //--- Check ADX filter if enabled
    bool trend_strong_enough = true;
    if(UseADXFilter)
    {
        double current_adx = adx[0];
        trend_strong_enough = (current_adx > ADXThreshold);
    }
    
    //--- SIMPLIFIED TRADING CONDITIONS - More likely to trigger
    
    // Buy Signal: RSI oversold OR rising from oversold + Positive momentum + Volume spike
    if((current_rsi < RSIOversold || (previous_rsi < RSIOversold && current_rsi > RSIOversold)) 
       && current_roc > 0.5  // Reduced from 1.0
       && volume_spike
       && trend_strong_enough)
    {
        if(CountPositions(ORDER_TYPE_BUY) == 0)
        {
            Print("BUY SIGNAL - RSI: ", current_rsi, " ROC: ", current_roc, "% Volume Spike: ", volume_spike);
            OpenPosition(ORDER_TYPE_BUY, "Fast Momentum Buy");
        }
    }
    
    // Sell Signal: RSI overbought OR falling from overbought + Negative momentum + Volume spike
    else if((current_rsi > RSIOverbought || (previous_rsi > RSIOverbought && current_rsi < RSIOverbought)) 
            && current_roc < -0.5  // Reduced from -1.0
            && volume_spike
            && trend_strong_enough)
    {
        if(CountPositions(ORDER_TYPE_SELL) == 0)
        {
            Print("SELL SIGNAL - RSI: ", current_rsi, " ROC: ", current_roc, "% Volume Spike: ", volume_spike);
            OpenPosition(ORDER_TYPE_SELL, "Fast Momentum Sell");
        }
    }
    
    //--- ALTERNATIVE: Simple breakout strategy without volume requirement
    static int no_volume_trade_count = 0;
    if(no_volume_trade_count < 3) // Limit this to 3 trades max
    {
        // Simple momentum breakout without volume
        if(current_roc > ROCThreshold && current_rsi > 50 && current_rsi < 80)
        {
            if(CountPositions(ORDER_TYPE_BUY) == 0)
            {
                Print("BREAKOUT BUY - RSI: ", current_rsi, " ROC: ", current_roc, "%");
                OpenPosition(ORDER_TYPE_BUY, "Breakout Buy");
                no_volume_trade_count++;
            }
        }
        else if(current_roc < -ROCThreshold && current_rsi < 50 && current_rsi > 20)
        {
            if(CountPositions(ORDER_TYPE_SELL) == 0)
            {
                Print("BREAKOUT SELL - RSI: ", current_rsi, " ROC: ", current_roc, "%");
                OpenPosition(ORDER_TYPE_SELL, "Breakout Sell");
                no_volume_trade_count++;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Open trading position                                            |
//+------------------------------------------------------------------+
void OpenPosition(ENUM_ORDER_TYPE order_type, string comment)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    double price = (order_type == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double sl = 0, tp = 0;
    
    //--- Calculate Stop Loss and Take Profit
    if(StopLoss > 0)
    {
        sl = (order_type == ORDER_TYPE_BUY) ? price - StopLoss * _Point : price + StopLoss * _Point;
    }
    
    if(TakeProfit > 0)
    {
        tp = (order_type == ORDER_TYPE_BUY) ? price + TakeProfit * _Point : price - TakeProfit * _Point;
    }
    
    ZeroMemory(request);
    ZeroMemory(result);
    
    request.action = TRADE_ACTION_DEAL;
    request.symbol = _Symbol;
    request.volume = LotSize;
    request.type = order_type;
    request.price = price;
    request.sl = sl;
    request.tp = tp;
    request.deviation = 20;
    request.magic = MagicNumber;
    request.comment = comment;
    request.type_filling = ORDER_FILLING_IOC;
    
    if(OrderSend(request, result))
    {
        Print("Order opened successfully: ", comment, " Ticket: ", result.order, " Price: ", price);
    }
    else
    {
        Print("Error opening order: ", GetLastError(), " ", comment);
    }
}

//+------------------------------------------------------------------+
//| Count positions by type                                          |
//+------------------------------------------------------------------+
int CountPositions(ENUM_ORDER_TYPE type)
{
    int count = 0;
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
           PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
           PositionGetInteger(POSITION_TYPE) == type)
        {
            count++;
        }
    }
    return count;
}

//+------------------------------------------------------------------+
//| Manage trailing stop                                             |
//+------------------------------------------------------------------+
void ManageTrailingStop()
{
    for(int i = 0; i < PositionsTotal(); i++)
    {
        ulong ticket = PositionGetTicket(i);
        if(PositionGetString(POSITION_SYMBOL) == _Symbol && 
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
            double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
            double current_sl = PositionGetDouble(POSITION_SL);
            double current_price = (type == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            
            double new_sl = 0;
            
            if(type == POSITION_TYPE_BUY)
            {
                new_sl = current_price - TrailingStop * _Point;
                if(new_sl > current_sl && new_sl > open_price)
                {
                    ModifyStopLoss(ticket, new_sl);
                }
            }
            else if(type == POSITION_TYPE_SELL)
            {
                new_sl = current_price + TrailingStop * _Point;
                if((new_sl < current_sl || current_sl == 0) && new_sl < open_price)
                {
                    ModifyStopLoss(ticket, new_sl);
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Modify stop loss                                                 |
//+------------------------------------------------------------------+
void ModifyStopLoss(ulong ticket, double new_sl)
{
    MqlTradeRequest request = {};
    MqlTradeResult result = {};
    
    ZeroMemory(request);
    ZeroMemory(result);
    
    request.action = TRADE_ACTION_SLTP;
    request.position = ticket;
    request.symbol = _Symbol;
    request.sl = new_sl;
    request.magic = MagicNumber;
    
    if(OrderSend(request, result))
    {
        Print("Stop loss modified for ticket: ", ticket);
    }
    else
    {
        Print("Error modifying stop loss: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| Calculate moving average of array                                |
//+------------------------------------------------------------------+
double CalculateMA(double &array[], int period)
{
    double sum = 0.0;
    int count = MathMin(period, ArraySize(array));
    
    for(int i = 0; i < count; i++)
    {
        sum += array[i];
    }
    
    return sum / count;
}

//+------------------------------------------------------------------+
//| Get current spread in points                                     |
//+------------------------------------------------------------------+
int GetSpread()
{
    return (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
}