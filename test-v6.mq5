//+------------------------------------------------------------------+
//|                                                  MA8AngleEA.mq5  |
//|                        Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link      "https://www.mql5.com"
#property version   "1.00"

//--- input parameters
input int            MAPeriod = 8;        // Moving Average Period
input ENUM_MA_METHOD MAMethod = MODE_SMA; // Moving Average Method
input int            AnglePeriod = 5;     // Period for angle calculation
input bool           ShowAlerts = true;   // Show alert messages

//--- global variables
int maHandle;
double maBuffer[];
double angleBuffer[];

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- create MA handle
   maHandle = iMA(_Symbol, _Period, MAPeriod, 0, MAMethod, PRICE_CLOSE);
   
   if(maHandle == INVALID_HANDLE)
   {
      Print("Error creating MA handle");
      return(INIT_FAILED);
   }
   
   //--- set arrays as series
   ArraySetAsSeries(maBuffer, true);
   ArraySetAsSeries(angleBuffer, true);
   
   Print("MA8 Angle Detector EA started successfully");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Get MA values
   if(CopyBuffer(maHandle, 0, 0, AnglePeriod + 2, maBuffer) < AnglePeriod + 2)
   {
      Print("Error copying MA buffer");
      return;
   }
   
   //--- Calculate current angle
   double currentAngle = CalculateAngle();
   
   //--- Display comments
   DisplayAngleComments(currentAngle);
   
   //--- Optional: Show alerts for strong trends
   if(ShowAlerts)
   {
      CheckForAlerts(currentAngle);
   }
}

//+------------------------------------------------------------------+
//| Calculate MA angle                                               |
//+------------------------------------------------------------------+
double CalculateAngle()
{
   if(ArraySize(maBuffer) < AnglePeriod + 1)
      return 0;
   
   double currentMA = maBuffer[0];
   double previousMA = maBuffer[AnglePeriod];
   
   if(previousMA == 0) return 0;
   
   // Calculate percentage change over the period
   double percentageChange = ((currentMA - previousMA) / previousMA) * 100;
   
   // Convert to angle (approximate - 1% change ≈ 1 degree)
   // You can adjust this multiplier based on your preference
   double angle = percentageChange * 10.0; // Increased multiplier for better sensitivity
   
   return angle*100;
}

//+------------------------------------------------------------------+
//| Display angle comments on chart                                  |
//+------------------------------------------------------------------+
void DisplayAngleComments(double angle)
{
   string commentText = "";
   commentText += "=== 8-Period MA Angle Analysis ===\n";
   commentText += "Current MA8 Value: " + DoubleToString(maBuffer[0], _Digits) + "\n";
   commentText += "Current Angle: " + DoubleToString(angle, 2) + "°\n";
   commentText += "Trend Strength: " + GetAngleDescription(angle) + "\n";
   commentText += "------------------------\n";
   
   // Add historical angle context
   if(ArraySize(maBuffer) >= 3)
   {
      commentText += "Previous MA: " + DoubleToString(maBuffer[1], _Digits) + "\n";
      commentText += "MA Direction: " + (maBuffer[0] > maBuffer[1] ? "UP" : "DOWN") + "\n";
   }
   
   commentText += "Time: " + TimeToString(TimeCurrent()) + "\n";
   
   Comment(commentText);
}

//+------------------------------------------------------------------+
//| Get descriptive text for angle                                   |
//+------------------------------------------------------------------+
string GetAngleDescription(double angle)
{
   if(angle > 45) return "🚀 STRONG UPTREND";
   if(angle > 20) return "📈 UPTREND";
   if(angle > 5) return "↗️ SLIGHT UPTREND";
   if(angle > -5) return "➡️ FLAT/RANGING";
   if(angle > -20) return "↘️ SLIGHT DOWNTREND";
   if(angle > -45) return "📉 DOWNTREND";
   return "🔻 STRONG DOWNTREND";
}

//+------------------------------------------------------------------+
//| Check for alerts based on angle                                  |
//+------------------------------------------------------------------+
void CheckForAlerts(double angle)
{
   static double lastAlertAngle = 0;
   static datetime lastAlertTime = 0;
   
   // Only alert once per significant change or every hour
   if(TimeCurrent() - lastAlertTime < 3600) // 1 hour cooldown
      return;
   
   if((angle > 45 && lastAlertAngle <= 45) || 
      (angle < -45 && lastAlertAngle >= -45))
   {
      string message = "STRONG TREND ALERT: MA8 Angle at " + DoubleToString(angle, 2) + "° - " + GetAngleDescription(angle);
      Alert(message);
      lastAlertAngle = angle;
      lastAlertTime = TimeCurrent();
   }
   else if((angle > 20 && lastAlertAngle <= 20) || 
           (angle < -20 && lastAlertAngle >= -20))
   {
      string message = "TREND CHANGE: MA8 Angle at " + DoubleToString(angle, 2) + "° - " + GetAngleDescription(angle);
      Alert(message);
      lastAlertAngle = angle;
      lastAlertTime = TimeCurrent();
   }
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- release MA handle
   if(maHandle != INVALID_HANDLE)
      IndicatorRelease(maHandle);
   
   Comment(""); // Clear comments
   Print("MA8 Angle Detector EA removed");
}