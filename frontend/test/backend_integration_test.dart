import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/assessment/providers/assessment_session_provider.dart';
import 'package:medoracle/features/dashboard/providers/dashboard_providers.dart';
import 'package:medoracle/features/intake/providers/as4_labs_vitals_provider.dart';
import 'package:medoracle/features/simulation/providers/simulation_providers.dart';

void main() {
  group('MedOracle Frontend-Backend Integration', () {
    test('AuthController login, token refresh on 401, and logout', () async {
      var meCalls = 0;
      final mockClient = MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'acc-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/refresh') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'acc-2',
              'refresh_token': 'ref-2',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          meCalls++;
          if (meCalls == 1) {
            return http.Response(
              jsonEncode(<String, dynamic>{'detail': 'Token expired'}),
              401,
            );
          }
          expect(req.headers['Authorization'], 'Bearer acc-2');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'user-1',
              'email': 'aisha@medoracle.ai',
              'full_name': 'Aisha Khan',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'aisha@medoracle.ai',
            password: 'Password123!',
          );
      expect(ok, isTrue);
      final authState = container.read(authControllerProvider);
      expect(authState.isAuthenticated, isTrue);
      expect(authState.accessToken, 'acc-2');
      expect(authState.user?.fullName, 'Aisha Khan');
      expect(container.read(dashboardUserProvider).firstName, 'Aisha');

      container.read(authControllerProvider.notifier).logout();
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(container.read(dashboardUserProvider).firstName, 'there');
      expect(container.read(latestRiskResultProvider), isNull);
      expect(container.read(recentAssessmentsProvider), isEmpty);
    });

    test('Full intake submission updates assessment, dashboard, and doctors',
        () async {
      final calledEndpoints = <String>[];
      final mockClient = MockClient((http.Request req) async {
        calledEndpoints.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'u-1',
              'email': 'patient@medoracle.ai',
              'full_name': 'Bilal Ahmed',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/medical-history/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'mh-1'}), 200);
        }
        if (req.url.path == '/api/v1/symptoms/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'sym-1'}), 201);
        }
        if (req.url.path == '/api/v1/laboratory/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'lab-1'}), 201);
        }
        if (req.url.path == '/api/v1/analysis/run') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'session_id': 'sess-run-1',
              'status': 'completed',
              'urgency_level': 'urgent',
              'consensus_score': 78.5,
              'patient_assessment': <String, dynamic>{
                'user_id': 'u-1',
                'patient_age': 45,
                'patient_gender': 'male',
                'cardiovascular': <String, dynamic>{'risk_percentage': 31.4},
                'diabetes': <String, dynamic>{'risk_percentage': 18.2},
                'clinical_summary': 'Elevated cardiometabolic profile.',
              },
              'consensus_verdict': <String, dynamic>{
                'primary_condition': 'Elevated Cardiovascular Risk',
              },
              'disease_trajectory': <String, dynamic>{
                'forecast_id': 'fc-1',
                'overall_direction': 'stable',
              },
              'doctor_recommendations': <Map<String, dynamic>>[
                <String, dynamic>{
                  'distance_km': 2.3,
                  'name': 'Dr. Tariq Mahmood',
                  'specialty': 'Cardiologist',
                  'hospital_clinic': 'Heart Care Clinic',
                  'experience_years': 14,
                  'available_days': <String>['Mon', 'Wed'],
                  'is_available': true,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).login(
            email: 'patient@medoracle.ai',
            password: 'Password123!',
          );

      container.read(as4LabsProvider.notifier).setBloodField(0, '5.8');

      final ok = await container
          .read(assessmentSessionProvider.notifier)
          .submitFullIntakeAndAssess();
      expect(ok, isTrue);

      expect(calledEndpoints, containsAll(<String>[
        'PUT /api/v1/medical-history/',
        'POST /api/v1/symptoms/',
        'POST /api/v1/laboratory/',
        'POST /api/v1/analysis/run',
      ]));

      final session = container.read(assessmentSessionProvider);
      expect(session.cardiovascularRiskPercent, 31.4);
      expect(session.doctors.length, 1);
      expect(session.doctors.first.name, 'Dr. Tariq Mahmood');

      final latestRisk = container.read(latestRiskResultProvider);
      expect(latestRisk?.score, 31);
      expect(container.read(recentAssessmentsProvider).first.title,
          'Multi-Model Risk Assessment');
    });

    test('Counterfactual simulation calls backend and updates risk projection',
        () async {
      final mockClient = MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'u-1',
              'email': 'sim@medoracle.ai',
              'full_name': 'Sara Ali',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/counterfactual/simulate') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'scenario_id': 'sc-99',
              'horizon_comparisons': <Map<String, dynamic>>[
                <String, dynamic>{
                  'horizon_days': 365,
                  'baseline_risk_percent': 29.0,
                  'counterfactual_risk_percent': 17.0,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).login(
            email: 'sim@medoracle.ai',
            password: 'Password123!',
          );
      container.read(lifestyleInputsProvider.notifier).setQuitSmoking(true);

      await container
          .read(counterfactualSimulationProvider.notifier)
          .simulateWithBackend();

      final simState = container.read(counterfactualSimulationProvider);
      expect(simState.scenarioId, 'sc-99');
      expect(simState.simulatedPercent, 17.0);

      final projection = container.read(riskProjectionProvider);
      expect(projection.baseline, 29);
      expect(projection.simulated, 17);
    });
  });
}

