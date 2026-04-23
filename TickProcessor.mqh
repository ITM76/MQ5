// Utilities.mqh
#ifndef UTILITIES_MQH
#define UTILITIES_MQH

#include <Math\Alglib\alglib.mqh>

class CTickProcessor
{
 public:
   // Simple moving average
   static double SMA(double &array[], int period, int index)
   {
      if (index < period || ArraySize(array) < period)
         return 0;

      double sum = 0;
      for (int i = 0; i < period; i++)
      {
         sum += array[index - i];
      }
      return sum / period;
   }

   // Exponential moving average
   static double EMA(double &array[], int period, int index)
   {
      if (index < period || ArraySize(array) < period)
         return 0;

      double multiplier = 2.0 / (period + 1);
      double ema = array[index - period + 1];

      for (int i = index - period + 2; i <= index; i++)
      {
         ema = (array[i] - ema) * multiplier + ema;
      }
      return ema;
   }

   // Standard deviation
   static double StdDev(double &array[], int period, int index)
   {
      if (index < period || ArraySize(array) < period)
         return 0;

      double mean = 0;
      for (int i = 0; i < period; i++)
      {
         mean += array[index - i];
      }
      mean /= period;

      double variance = 0;
      for (int i = 0; i < period; i++)
      {
         double diff = array[index - i] - mean;
         variance += diff * diff;
      }

      return MathSqrt(variance / period);
   }

   // Normalize array to [0, 1]
   static void NormalizeArray(double &array[])
   {
      int size = ArraySize(array);
      if (size == 0)
         return;

      double min_val = array[0];
      double max_val = array[0];

      for (int i = 1; i < size; i++)
      {
         if (array[i] < min_val)
            min_val = array[i];
         if (array[i] > max_val)
            max_val = array[i];
      }

      double range = max_val - min_val;
      if (range > 0)
      {
         for (int i = 0; i < size; i++)
         {
            array[i] = (array[i] - min_val) / range;
         }
      }
   }

   // Standardize array (z-score normalization)
   static void StandardizeArray(double &array[])
   {
      int size = ArraySize(array);
      if (size < 2)
         return;

      double sum = 0;
      for (int i = 0; i < size; i++)
      {
         sum += array[i];
      }
      double mean = sum / size;

      double sum_sq = 0;
      for (int i = 0; i < size; i++)
      {
         double diff = array[i] - mean;
         sum_sq += diff * diff;
      }
      double std_dev = MathSqrt(sum_sq / (size - 1));

      if (std_dev > 0)
      {
         for (int i = 0; i < size; i++)
         {
            array[i] = (array[i] - mean) / std_dev;
         }
      }
   }

   // Calculate correlation coefficient
   static double Correlation(double &array1[], double &array2[])
   {
      int size = ArraySize(array1);
      if (size != ArraySize(array2) || size < 2)
         return 0;

      double sum1 = 0, sum2 = 0, sum12 = 0;
      double sum1_sq = 0, sum2_sq = 0;

      for (int i = 0; i < size; i++)
      {
         sum1 += array1[i];
         sum2 += array2[i];
         sum12 += array1[i] * array2[i];
         sum1_sq += array1[i] * array1[i];
         sum2_sq += array2[i] * array2[i];
      }

      double numerator = size * sum12 - sum1 * sum2;
      double denominator = MathSqrt((size * sum1_sq - sum1 * sum1) * (size * sum2_sq - sum2 * sum2));

      if (denominator > 0)
      {
         return numerator / denominator;
      }
      return 0;
   }
};

#endif