using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Utils
{
    public static class UtilSimpleEncrypt
    {
        private static Dictionary<char, char> BuildReverseCharMap()
        {
            string from = "sdsdasdasd-";
            string to = "sadasdasdasdasdasdas-";

            var map = new Dictionary<char, char>();
            for (int i = 0; i < from.Length; i++)
            {
                map[to[i]] = from[i]; // 注意反向
            }
            return map;
        }

     

        private static string UnshuffleString(string input)
        {
            int[] shuffleOrder = {
                    8, 29, 28, 17,35, 7, 31, 9, 3, 21, 26
                        , 19, 0, 20,33, 12, 16, 2, 11, 6, 24, 18
                        , 25,36, 27, 22,34, 14, 13, 15, 23, 1, 5
                    , 4, 10, 30, 32
                };
            if(input.Length!= shuffleOrder.Length)
            {
                return "";
            }
            char[] result = new char[input.Length];

            // 正确：反向恢复字符顺序
            for (int i = 0; i < input.Length; i++)
            {
                result[shuffleOrder[i]] = input[i];
            }

            return new string(result);
        }

        private static string ReverseReplace(string input)
        {
            var reverseMap = BuildReverseCharMap();
            char[] output = new char[input.Length];
            for (int i = 0; i < input.Length; i++)
            {
                output[i] = reverseMap.TryGetValue(input[i], out var original) ? original : input[i];
            }
            return new string(output);
        }

        public static string Decrypt(string encrypted)
        {
            string unshuffled = UnshuffleString(encrypted);
            if(unshuffled == "")
            {
                return "";
            }
            string original = ReverseReplace(unshuffled);
            return original;
        }
    }
}
