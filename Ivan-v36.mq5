//+------------------------------------------------------------------+
//|                                                     Ivan-v36.mq5 |
//|                                         Copyright 2025, YourName |
//|                                                 https://mql5.com |
//| 03.08.2025 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, YourName"
#property link "https://mql5.com"
#property version "1.00"

#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
input int InpMagic = 123456;    // Magic number for the expert
input int Slippage = 1;         // Slippage for trades
input double Lot = 0.01;        // Trade volume
input double StopLoss = 20;     // Stop loss in points
input double TakeProfit = 0;    // Take profit in points
input double TrailingStop = 10; // Trailing stop in points
input double Commission = 0.0;  // Commission per trade in points
input double MaxSpread = 6;     // Maximum spread limit in points

double Profit = 0;
double RecoveryProfit = 0;

int numberOfBuyStop = 0;    // Counter for Buy Stop orders
int numberOfSellStop = 0;   // Counter for Sell Stop orders
int numberOfSellOrders = 0; // Counter for pending orders
int numberOfBuyOrders = 0;  // Counter for pending orders

double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = 0;
double currentSellProfitMax = 0;
double currentBuyProfitMin = 0;
double currentSellProfitMin = 0;
double currentProfit = 0;
double buyPrice = 0;
double sellPrice = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   //---
   trade.SetExpertMagicNumber(InpMagic);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   //---
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
   double currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   if (currentSpreadPoints > MaxSpread)
   {
      return;
   }
   // CountPendingOrders(numberOfBuyStop, numberOfSellStop, InpMagic);
   CountOpenOrders(numberOfBuyOrders, numberOfSellOrders, numberOfBuyStop, numberOfSellStop, InpMagic);
   GetStatistics();
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if (numberOfBuyStop == 0 && numberOfBuyOrders == 0)
   {
      buyPrice = NormalizeDouble(ask + (10 * _Point), _Digits);

      double SLB = NormalizeDouble(buyPrice - (StopLoss * _Point), _Digits);
      double TPB = NormalizeDouble(buyPrice + (TakeProfit * _Point), _Digits);
      trade.BuyStop(Lot, buyPrice, _Symbol, SLB, TakeProfit == 0 ? 0 : TPB, ORDER_TIME_GTC, 0, NULL);
   }

   if (numberOfSellStop == 0 && numberOfSellOrders == 0)
   {
      sellPrice = NormalizeDouble(bid - (10 * _Point), _Digits);
      double SLS = NormalizeDouble(sellPrice + (StopLoss * _Point), _Digits);
      double TPS = NormalizeDouble(sellPrice - (TakeProfit * _Point), _Digits);
      trade.SellStop(Lot, sellPrice, _Symbol, SLS, TakeProfit == 0 ? 0 : TPS, ORDER_TIME_GTC, 0, NULL);
   }
   if (numberOfBuyOrders > 0 && numberOfSellOrders == 0)
   {
      UpdateSellStopOrders();
   }
   if (numberOfSellOrders > 0 && numberOfBuyOrders == 0)
   {
      UpdateBuyStopOrders();
   }

   Comment("Profit: ", DoubleToString(Profit, 2), "\n",
           "RecoveryProfit: ", DoubleToString(RecoveryProfit, 2), "\n",
           "Buy Stop Orders: ", IntegerToString(numberOfBuyStop), "\n",
           "Sell Stop Orders: ", IntegerToString(numberOfSellStop), "\n",
           "Sell Orders: ", IntegerToString(numberOfSellOrders), "\n",
           "Buy Orders: ", IntegerToString(numberOfBuyOrders), "\n",
           "Buy Profit: ", DoubleToString(currentBuyProfit, 2), "\n",
           "Sell Profit: ", DoubleToString(currentSellProfit, 2), "\n",
           "Max Buy Profit: ", DoubleToString(currentBuyProfitMax, 2), "\n",
           "Max Sell Profit: ", DoubleToString(currentSellProfitMax, 2), "\n",
           "Min Buy Profit: ", DoubleToString(currentBuyProfitMin, 2), "\n",
           "Min Sell Profit: ", DoubleToString(currentSellProfitMin, 2), "\n",
           "Current Profit: ", DoubleToString(currentProfit, 2));
}

//+------------------------------------------------------------------+
//| Method to update BuyStop orders to be 2 pips below current Ask   |
//+------------------------------------------------------------------+
void UpdateBuyStopOrders()
{
   // Get current Ask price
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double newPrice = NormalizeDouble(currentAsk - (20 * _Point), _Digits);

   // Check all pending orders
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         // Check if it's our BuyStop order for this symbol and magic number
         if (ordInfo.Symbol() == _Symbol &&
             ordInfo.Magic() == InpMagic &&
             ordInfo.OrderType() == ORDER_TYPE_BUY_STOP)
         {
            double currentOrderPrice = ordInfo.PriceOpen();

            // If price difference is more than 0.5 pip, modify the order
            if (MathAbs(newPrice - currentOrderPrice) > (0.5 * _Point))
            {
               // Calculate new SL/TP (keeping same distances)
               double currentSL = ordInfo.StopLoss();
               double currentTP = ordInfo.TakeProfit();

               double newSL = 0, newTP = 0;

               if (currentSL != 0)
                  newSL = NormalizeDouble(newPrice - (currentOrderPrice - currentSL), _Digits);

               if (currentTP != 0)
                  newTP = NormalizeDouble(newPrice + (currentTP - currentOrderPrice), _Digits);

               // Modify the order
               trade.OrderModify(ordInfo.Ticket(), newPrice, newSL, newTP, 0, 0);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Method to update SellStop orders to be 2 pips above current Bid  |
//+------------------------------------------------------------------+
void UpdateSellStopOrders()
{
   // Get current Bid price
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double newPrice = NormalizeDouble(currentBid + (20 * _Point), _Digits);

   // Check all pending orders
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         // Check if it's our SellStop order for this symbol and magic number
         if (ordInfo.Symbol() == _Symbol &&
             ordInfo.Magic() == InpMagic &&
             ordInfo.OrderType() == ORDER_TYPE_SELL_STOP)
         {
            double currentOrderPrice = ordInfo.PriceOpen();

            // If price difference is more than 0.5 pip, modify the order
            if (MathAbs(newPrice - currentOrderPrice) > (0.5 * _Point))
            {
               // Calculate new SL/TP (keeping same distances)
               double currentSL = ordInfo.StopLoss();
               double currentTP = ordInfo.TakeProfit();

               double newSL = 0, newTP = 0;

               if (currentSL != 0)
                  newSL = NormalizeDouble(newPrice + (currentSL - currentOrderPrice), _Digits);

               if (currentTP != 0)
                  newTP = NormalizeDouble(newPrice - (currentOrderPrice - currentTP), _Digits);

               // Modify the order
               trade.OrderModify(ordInfo.Ticket(), newPrice, newSL, newTP, 0, 0);
            }
         }
      }
   }
}

void GetStatistics()
{

   currentBuyProfit = 0;
   currentSellProfit = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         string symbol = posInfo.Symbol();
         if (symbol == _Symbol && posInfo.Magic() == InpMagic)
         {
            // Calculate total profit for the current symbol and magic number
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (positionType == POSITION_TYPE_BUY)
            {
               currentBuyProfit += PositionGetDouble(POSITION_PROFIT);
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSellProfit += PositionGetDouble(POSITION_PROFIT);
            }
         }
      }
   }
   currentProfit = currentBuyProfit + currentSellProfit;
   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, currentBuyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, currentSellProfit);
}

void CountOpenOrders(int &openBuyPositions,  // Count of open buy positions
                     int &openSellPositions, // Count of open sell positions
                     int &pendingBuyOrders,  // Count of pending buy orders
                     int &pendingSellOrders, // Count of pending sell orders
                     int magicNumber = 0)    // Magic number filter (0 = all)
{
   // Initialize counters
   openBuyPositions = 0;
   openSellPositions = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;

   // Objects for position and order info
   CPositionInfo positionInfo;
   COrderInfo orderInfo;

   // Count open positions
   for (int i = 0; i < PositionsTotal(); i++)
   {
      if (positionInfo.SelectByIndex(i))
      {
         if (positionInfo.Symbol() == _Symbol &&
             (magicNumber == 0 || positionInfo.Magic() == magicNumber))
         {
            if (positionInfo.PositionType() == POSITION_TYPE_BUY)
               openBuyPositions++;
            else if (positionInfo.PositionType() == POSITION_TYPE_SELL)
               openSellPositions++;
         }
      }
   }

   // Count pending orders
   for (int i = 0; i < OrdersTotal(); i++)
   {
      if (orderInfo.SelectByIndex(i))
      {
         if (orderInfo.Symbol() == _Symbol &&
             (magicNumber == 0 || orderInfo.Magic() == magicNumber))
         {
            ENUM_ORDER_TYPE orderType = orderInfo.OrderType();
            if (orderType == ORDER_TYPE_BUY_LIMIT || orderType == ORDER_TYPE_BUY_STOP)
               pendingBuyOrders++;
            else if (orderType == ORDER_TYPE_SELL_LIMIT || orderType == ORDER_TYPE_SELL_STOP)
               pendingSellOrders++;
         }
      }
   }
}