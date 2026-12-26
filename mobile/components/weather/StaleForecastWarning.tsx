import { Text } from 'react-native';
import { staleForecastWarning } from '@saltgoat/shared/utils/weather';
import { colors } from '@/lib/theme/colors';

export function StaleForecastWarning({ fetchedAt }: { fetchedAt: string }) {
  const warning = staleForecastWarning(fetchedAt);
  if (!warning) return null;

  return (
    <Text
      accessibilityRole="alert"
      style={{
        fontFamily: 'Inter-Medium',
        fontSize: 13,
        color: colors.light.textPrimary,
        backgroundColor: colors.semantic.warning + '26',
        borderColor: colors.semantic.warning,
        borderWidth: 1,
        borderRadius: 10,
        padding: 12,
      }}
    >
      {warning}
    </Text>
  );
}
